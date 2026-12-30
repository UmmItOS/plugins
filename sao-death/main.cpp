#include <algorithm>
#include <chrono>
#include <stdexcept>
#include <string>
#include <vector>

#include <hyprland/src/config/ConfigValue.hpp>
#include <hyprland/src/config/values/types/IntValue.hpp>
#include <hyprland/src/desktop/rule/windowRule/WindowRuleApplicator.hpp>
#include <hyprland/src/desktop/view/window/Window.hpp>
#include <hyprland/src/desktop/view/window/WindowBackend.hpp>
#include <hyprland/src/desktop/view/window/WindowPresentation.hpp>
#include <hyprland/src/event/EventBus.hpp>
#include <hyprland/src/output/Monitor.hpp>
#include <hyprland/src/plugins/PluginAPI.hpp>
#include <hyprland/src/render/Framebuffer.hpp>
#include <hyprland/src/render/OpenGL.hpp>
#include <hyprland/src/render/Renderer.hpp>
#include <hyprland/src/render/Shader.hpp>
#include <hyprland/src/render/pass/PassElement.hpp>

#include "shaders.hpp"

using Clock = std::chrono::steady_clock;

struct SDeath {
    PHLMONITORREF            monitor;
    PHLWINDOWREF             windowWithOurNoAnim;
    SP<Render::IFramebuffer> snapshot; // the size of the monitor, with only the window drawn
    CBox                     windowPixels;
    Clock::time_point        start;
    float                    seconds = 0.F;
    float                    seed    = 0.F;
    bool                     killed  = false;

    float                    progress() const {
        return std::chrono::duration<float>(Clock::now() - start).count() / seconds;
    }
};

struct SPlugin {
    SP<Config::Values::CIntValue>    duration;
    SP<CShader>                      shader = makeShared<CShader>();
    GLuint                           vao = 0;
    std::vector<SP<SDeath>>          deaths;
    pid_t                            killedPid = 0;
    std::vector<CHyprSignalListener> listeners;
};

static UP<SPlugin> g_plugin;

static GLint       uniform(const char* name) {
    return glGetUniformLocation(g_plugin->shader->program(), name);
}

class CShatterPassElement : public IPassElement {
  public:
    CShatterPassElement(SP<SDeath> death) : m_death(death) {}

    std::vector<UP<IPassElement>> draw(Render::CRenderContext& ctx) override {
        constexpr float SHARD_LOGICAL_PX = 64.F;

        const auto      MONITOR = m_death->monitor.lock();
        const auto      TEX     = m_death->snapshot->getTexture();
        if (!MONITOR || !TEX)
            return {};

        CBox screen = {{}, MONITOR->m_transformedSize};
        ctx.m_data.renderModif.applyToBox(screen);
        const auto  PROJ  = g_pHyprRenderer->projectBoxToTarget(ctx, screen);
        const auto& BOX   = m_death->windowPixels;
        const float SCALE = MONITOR->m_scale;
        const int   COLS  = std::max(2, sc<int>(BOX.w / (SHARD_LOGICAL_PX * SCALE)));
        const int   ROWS  = std::max(2, sc<int>(BOX.h / (SHARD_LOGICAL_PX * SCALE)));

        auto&       gl = *Render::GL::g_pHyprOpenGL;
        gl.useShader(g_plugin->shader);
        gl.blend(true);
        gl.setActiveTexture(GL_TEXTURE0);
        TEX->bind();
        TEX->setTexParameter(GL_TEXTURE_MAG_FILTER, GL_LINEAR);
        TEX->setTexParameter(GL_TEXTURE_MIN_FILTER, GL_LINEAR);

        glUniformMatrix3fv(uniform("proj"), 1, GL_TRUE, PROJ.getMatrix().data());
        glUniform1i(uniform("tex"), 0);
        glUniform2f(uniform("screen"), MONITOR->m_transformedSize.x, MONITOR->m_transformedSize.y);
        glUniform4f(uniform("box"), BOX.x, BOX.y, BOX.w, BOX.h);
        glUniform2i(uniform("grid"), COLS, ROWS);
        glUniform1f(uniform("scale"), SCALE);
        glUniform1f(uniform("seed"), m_death->seed);
        glUniform1f(uniform("t"), std::clamp(m_death->progress(), 0.F, 1.F));
        if (m_death->killed)
            glUniform3f(uniform("tint"), 1.F, 0.2F, 0.27F);
        else
            glUniform3f(uniform("tint"), 0.27F, 0.72F, 1.F);

        glBindVertexArray(g_plugin->vao);
        ctx.m_data.damage.forEachRect([&](const auto& RECT) {
            gl.scissor(ctx, &RECT, ctx.m_data.transformDamage);
            glDrawArrays(GL_TRIANGLES, 0, COLS * ROWS * 6);
        });
        glBindVertexArray(0);
        TEX->unbind();

        return {};
    }

    bool needsLiveBlur(Render::CRenderContext&) override {
        return false;
    }

    bool needsPrecomputeBlur(Render::CRenderContext&) override {
        return false;
    }

    const char* passName() override {
        return "CShatterPassElement";
    }

    ePassElementType type() override {
        return EK_CUSTOM;
    }

  private:
    SP<SDeath> m_death;
};

static void onClose(PHLWINDOW window) {
    static auto PANIMATIONS = CConfigValue<Config::INTEGER>("animations:enabled");

    const auto  MONITOR = window->m_monitor.lock();
    auto&       rules   = *window->m_ruleApplicator;

    // Menus and tooltips of X11 apps are windows too. A window hidden from screen sharing keeps Hyprland's own fade, which respects that.
    if (!MONITOR || !*PANIMATIONS || window->backend().traits().suggestsNoBorder || rules.noAnim().valueOrDefault() || rules.noScreenShare().valueOrDefault() ||
        !g_pHyprRenderer->shouldRenderWindow(window))
        return;

    auto death      = makeShared<SDeath>();
    death->monitor  = MONITOR;
    death->snapshot = g_pHyprRenderer->makeSnapshotFB(window);
    if (!death->snapshot)
        return;

    using enum Desktop::View::IGeometric::eGeometricValueType;
    death->windowPixels     = CBox{window->position(GEOMETRIC_CURRENT) - MONITOR->m_position, window->size(GEOMETRIC_CURRENT)}
                     .expand(window->presentation().borderSize())
                     .scale(MONITOR->m_scale)
                     .round();
    death->start   = Clock::now();
    death->seconds = g_plugin->duration->value() / 1000.F;
    death->seed    = std::chrono::duration<float>(death->start.time_since_epoch() % std::chrono::seconds(100)).count();
    death->killed  = window->backend().pid() == g_plugin->killedPid;
    g_plugin->deaths.emplace_back(death);

    // Without this Hyprland would play its own closing animation as well.
    rules.noAnim().set(true, Desktop::Types::PRIORITY_SET_PROP);
    death->windowWithOurNoAnim = window;
    g_pHyprRenderer->damageMonitor(MONITOR);
}

// Apps that hide to the tray map the same window again later, so it must get its animations back.
static void restoreAnimations(SDeath& death) {
    if (const auto WINDOW = death.windowWithOurNoAnim.lock())
        WINDOW->m_ruleApplicator->noAnim().unset(Desktop::Types::PRIORITY_SET_PROP);
    death.windowWithOurNoAnim.reset();
}

static void restoreAnimationsAndDamage() {
    for (const auto& death : g_plugin->deaths) {
        restoreAnimations(*death);
        g_pHyprRenderer->damageMonitor(death->monitor.lock());
    }
}

static void damageThenForgetFinishedDeaths() {
    restoreAnimationsAndDamage();
    std::erase_if(g_plugin->deaths, [](const auto& death) { return death->monitor.expired() || death->progress() >= 1.F; });
}

static void onRenderStage(const Event::SRenderStageEvent& event) {
    if (event.stage == RENDER_POST_WINDOWS && event.context) {
        auto& ctx = event.context->get();
        if (ctx.m_renderingCapture || ctx.m_renderingSnapshot)
            return;

        for (const auto& death : g_plugin->deaths) {
            if (death->monitor == event.monitor)
                g_pHyprRenderer->addPassElement(ctx, makeUnique<CShatterPassElement>(death));
        }
    } else if (event.stage == RENDER_POST)
        damageThenForgetFinishedDeaths();
}

APICALL EXPORT std::string PLUGIN_API_VERSION() {
    return HYPRLAND_API_VERSION;
}

APICALL EXPORT PLUGIN_DESCRIPTION_INFO PLUGIN_INIT(HANDLE handle) {
    if (std::string{__hyprland_api_get_hash()} != __hyprland_api_get_client_hash())
        throw std::runtime_error("[sao-death] built for another Hyprland version, run make again");
    if (!Render::GL::g_pHyprOpenGL)
        throw std::runtime_error("[sao-death] needs the OpenGL renderer");

    g_plugin = makeUnique<SPlugin>();

    Render::GL::g_pHyprOpenGL->makeEGLCurrent();
    if (!g_plugin->shader->createProgram(VERTEX_SHADER, FRAGMENT_SHADER, true))
        throw std::runtime_error("[sao-death] the shader does not compile, see the Hyprland log");
    glGenVertexArrays(1, &g_plugin->vao);

    g_plugin->duration = makeShared<Config::Values::CIntValue>("plugin:sao_death:duration", "Length of the effect in milliseconds", 1100,
                                                               Config::Values::SIntValueOptions{.min = 100, .max = 10000});
    HyprlandAPI::addConfigValueV2(handle, g_plugin->duration);

    auto& events = Event::bus()->m_events;
    g_plugin->listeners.emplace_back(events.window.kill.listen([](PHLWINDOW window) { g_plugin->killedPid = window->backend().pid(); }));
    g_plugin->listeners.emplace_back(events.window.close.listen([](PHLWINDOW window) { onClose(window); }));
    g_plugin->listeners.emplace_back(events.render.stage.listen([](const Event::SRenderStageEvent& event) { onRenderStage(event); }));

    return {"sao-death", "Closed windows shatter like in Sword Art Online", "UmmItOS", "0.1.0"};
}

APICALL EXPORT void PLUGIN_EXIT() {
    restoreAnimationsAndDamage();

    auto& gl = *Render::GL::g_pHyprOpenGL;
    gl.makeEGLCurrent();
    glDeleteVertexArrays(1, &g_plugin->vao);
    // Hyprland remembers the bound program by id, and GL may give a deleted id to the next one.
    gl.useShader(gl.getShaderVariant(Render::SH_FRAG_PASSTHRURGBA));
    g_plugin.reset();
}
