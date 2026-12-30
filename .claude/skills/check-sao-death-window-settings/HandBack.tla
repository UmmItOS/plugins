------------------------------ MODULE HandBack ------------------------------
(* sao-death borrows a window's no_anim setting when the window closes, so that Hyprland's own  *)
(* closing animation stays off, and must hand it back. Apps that hide to the tray show the same *)
(* window again later. Every order of the events below is checked.                              *)
(*                                                                                              *)
(* Hyprland runs all of this on one thread, so each callback is one step. Hyprland names are    *)
(* from v0.57.2.                                                                                *)
EXTENDS FiniteSets

CONSTANTS
    Windows,
    UserSetsProp,    \* TRUE: the user may run set_prop no_anim on a window
    QuickReopen,     \* TRUE: a window may show again before the next frame is done
    Break            \* "none" is the real code, see the self-test in check.sh for the others

VARIABLES
    loaded,   \* the plugin is loaded
    mapped,   \* the window is on screen (CWindow::m_isMapped)
    rule,     \* noAnim() at PRIORITY_WINDOW_RULE: a window rule sets no_anim
    prop,     \* noAnim() at PRIORITY_SET_PROP: "unset", "on" or "off"
    user,     \* what the user last asked for at PRIORITY_SET_PROP
    borrowed, \* windows that some SDeath::windowWithOurNoAnim points to
    opening,  \* mapped, and the opening animation has not had its first tick
    framed,   \* a frame was completed since the window closed
    skipped,  \* the last opening animation was skipped against the user's settings
    doubled   \* the last close played both the shatter and Hyprland's own animation

vars == <<loaded, mapped, rule, prop, user, borrowed, opening, framed, skipped, doubled>>

(* COverridableVar::valueOrDefault(): the highest priority that has a value wins. *)
NoAnim(ruleSet, value) == IF value = "unset" THEN ruleSet ELSE value = "on"

Init ==
    /\ loaded = TRUE
    /\ mapped = [w \in Windows |-> TRUE]
    /\ rule \in [Windows -> BOOLEAN]
    /\ prop = [w \in Windows |-> "unset"]
    /\ user = prop
    /\ borrowed = {}
    /\ opening = {}
    /\ framed = [w \in Windows |-> TRUE]
    /\ skipped = {}
    /\ doubled = {}

(* main.cpp restoreAnimations(), for every window in ws: noAnim().unset(PRIORITY_SET_PROP) *)
HandBackAll(ws) == [w \in Windows |-> IF w \in ws THEN "unset" ELSE prop[w]]

(* CWindow::unmapWindow() emits window.close, main.cpp onClose() runs, and then unmapWindow()   *)
(* reads noAnim() again to decide on its own animation. One call, so one step.                  *)
CloseAndShatter(w) ==
    /\ loaded /\ mapped[w]
    /\ ~NoAnim(rule[w], prop[w])
    /\ prop' = IF Break = "does not borrow" THEN prop ELSE [prop EXCEPT ![w] = "on"]
    /\ borrowed' = borrowed \union {w}
    /\ doubled' = IF NoAnim(rule[w], prop'[w]) THEN doubled \ {w} ELSE doubled \union {w}
    /\ mapped' = [mapped EXCEPT ![w] = FALSE]
    /\ framed' = [framed EXCEPT ![w] = FALSE]
    /\ opening' = opening \ {w}
    /\ UNCHANGED <<loaded, rule, user, skipped>>

(* onClose() returned early (no_anim, no_screen_share, not visible, no snapshot), or no plugin. *)
CloseWithoutShatter(w) ==
    /\ mapped[w]
    /\ mapped' = [mapped EXCEPT ![w] = FALSE]
    /\ framed' = [framed EXCEPT ![w] = FALSE]
    /\ opening' = opening \ {w}
    /\ doubled' = doubled \ {w}
    /\ UNCHANGED <<loaded, rule, prop, user, borrowed, skipped>>

(* CWindow::mapWindow() on the same CWindow, for example an app that comes back from the tray.  *)
(* It keeps its m_ruleApplicator, and only the rule level of noAnim() is read again.            *)
Reopen(w) ==
    /\ ~mapped[w]
    /\ QuickReopen \/ framed[w]
    /\ mapped' = [mapped EXCEPT ![w] = TRUE]
    /\ opening' = opening \union {w}
    /\ \E r \in BOOLEAN : rule' = [rule EXCEPT ![w] = r]
    /\ skipped' = skipped \ {w}
    /\ UNCHANGED <<loaded, prop, user, borrowed, framed, doubled>>

(* CHyprAnimationManager::frameTick() -> handleUpdate(): with noAnim() set, jump to the end. *)
TickedSkipped ==
    skipped \union {w \in opening : NoAnim(rule[w], prop[w]) /\ ~NoAnim(rule[w], user[w])}

(* A tick without a completed frame: renderMonitor() returned early, or a scheduled tick. *)
AnimationTick ==
    /\ opening # {}
    /\ skipped' = TickedSkipped
    /\ opening' = {}
    /\ UNCHANGED <<loaded, mapped, rule, prop, user, borrowed, framed, doubled>>

(* renderMonitor(): frameTick() first, RENDER_POST last. On RENDER_POST of any monitor, main.cpp *)
(* onRenderStage() -> damageThenForgetFinishedDeaths() -> restoreAnimations() for every death.   *)
Frame ==
    /\ skipped' = TickedSkipped
    /\ opening' = {}
    /\ framed' = [w \in Windows |-> TRUE]
    /\ \E handsBack \in CASE ~loaded \/ Break = "never hands back" -> {FALSE}
                          [] Break = "hands back after the shatter" -> BOOLEAN
                          [] OTHER -> {TRUE} :
        IF handsBack
        THEN prop' = HandBackAll(borrowed) /\ borrowed' = {}
        ELSE /\ borrowed' = IF Break = "never hands back" THEN {} ELSE borrowed
             /\ UNCHANGED prop
    /\ UNCHANGED <<loaded, mapped, rule, user, doubled>>

(* Actions::setProp() -> parsePropTrivial() at PRIORITY_SET_PROP *)
UserSetProp(w) ==
    /\ UserSetsProp /\ mapped[w]
    /\ \E value \in {"unset", "on", "off"} :
        /\ prop' = [prop EXCEPT ![w] = value]
        /\ user' = [user EXCEPT ![w] = value]
    /\ UNCHANGED <<loaded, mapped, rule, borrowed, opening, framed, skipped, doubled>>

(* CRuleEngine::updateAllRules(), which skips windows that are not mapped *)
RulesChange(w) ==
    /\ mapped[w]
    /\ rule' = [rule EXCEPT ![w] = ~@]
    /\ UNCHANGED <<loaded, mapped, prop, user, borrowed, opening, framed, skipped, doubled>>

(* main.cpp PLUGIN_EXIT() -> restoreAnimationsAndDamage(), then g_plugin.reset() *)
PluginUnload ==
    /\ loaded
    /\ loaded' = FALSE
    /\ prop' = IF Break = "forgets on unload" THEN prop ELSE HandBackAll(borrowed)
    /\ borrowed' = {}
    /\ UNCHANGED <<mapped, rule, user, opening, framed, skipped, doubled>>

PluginLoad ==
    /\ ~loaded
    /\ loaded' = TRUE
    /\ UNCHANGED <<mapped, rule, prop, user, borrowed, opening, framed, skipped, doubled>>

Next ==
    \/ \E w \in Windows : CloseAndShatter(w)
    \/ \E w \in Windows : CloseWithoutShatter(w)
    \/ \E w \in Windows : Reopen(w)
    \/ \E w \in Windows : UserSetProp(w)
    \/ \E w \in Windows : RulesChange(w)
    \/ AnimationTick
    \/ Frame
    \/ PluginUnload
    \/ PluginLoad

Spec == Init /\ [][Next]_vars

-----------------------------------------------------------------------------
(* Once the plugin has let go of a window, its no_anim is what the user's settings say. *)
SettingSurvives ==
    \A w \in Windows \ borrowed : NoAnim(rule[w], prop[w]) = NoAnim(rule[w], user[w])

(* A window that comes back plays its opening animation, unless the user turned it off. *)
ReopenAnimates == skipped = {}

(* A window that shatters does not play Hyprland's own closing animation as well. *)
OneClosingEffect == doubled = {}
=============================================================================
