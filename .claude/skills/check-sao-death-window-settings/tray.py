# An X11 window that hides and shows again as the same window, like a tray app. Reads commands from a fifo.
import os
import sys
import tkinter

root = tkinter.Tk(className="tray")
root.configure(bg="#c8c8c8")
root.geometry("600x400")
commands = os.fdopen(os.open(sys.argv[1], os.O_RDWR), "r")


def run(*_):
    for step in {"hide": [root.withdraw], "show": [root.deiconify], "blink": [root.withdraw, root.deiconify]}[commands.readline().strip()]:
        step()
        root.update_idletasks()


root.tk.createfilehandler(commands, tkinter.READABLE, run)
root.mainloop()
