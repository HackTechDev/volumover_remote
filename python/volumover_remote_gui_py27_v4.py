# -*- coding: utf-8 -*-
"""
VoluMover Remote GUI v4 — Python 2.7 + Tkinter
Ajoute Save/Load/List/Delete de sélections persistantes côté serveur.
"""

from __future__ import print_function
import Tkinter as tk
import tkMessageBox
import tkFont
import os, time, json, uuid

def json_dump(obj): return json.dumps(obj, separators=(',',':'))

class App(object):
    def __init__(self, master):
        self.master = master
        master.title("VoluMover Remote — VoxelManip control (Py2.7) v4")
        self.font = tkFont.Font(size=10)

        self.world_var = tk.StringVar(value="")
        self.actor_var = tk.StringVar(value="singleplayer")
        self.step_var  = tk.StringVar(value="1")
        self.pivot_var = tk.StringVar(value="center")
        self.save_name_var = tk.StringVar(value="maison")

        # World / status
        top = tk.Frame(master); top.pack(padx=8, pady=6, fill="x")
        tk.Label(top, text="World path:").pack(side="left")
        tk.Entry(top, textvariable=self.world_var, width=48).pack(side="left", padx=6)
        tk.Button(top, text="Check", command=self.check_world).pack(side="left")
        self.status = tk.Label(top, text="Idle", fg="#555"); self.status.pack(side="left", padx=8)

        # Actor & options
        who = tk.Frame(master); who.pack(padx=8, pady=6, fill="x")
        tk.Label(who, text="Actor (player name):").pack(side="left")
        tk.Entry(who, textvariable=self.actor_var, width=24).pack(side="left", padx=6)
        tk.Label(who, text="Step:").pack(side="left")
        tk.Entry(who, textvariable=self.step_var, width=6).pack(side="left", padx=6)
        tk.Label(who, text="Pivot:").pack(side="left")
        tk.OptionMenu(who, self.pivot_var, "center", "min").pack(side="left")

        # Selection controls
        sel = tk.Frame(master, bd=1, relief="groove"); sel.pack(padx=8, pady=6, fill="x")
        tk.Label(sel, text="Selection (server-side corners)", font=self.font).pack(pady=2)
        tk.Button(sel, text="Corner 1 (player pos)", width=16, command=lambda:self.corner(1)).pack(side="left", padx=6, pady=6)
        tk.Button(sel, text="Corner 2 (player pos)", width=16, command=lambda:self.corner(2)).pack(side="left", padx=6, pady=6)
        tk.Button(sel, text="Show selection", width=16, command=self.show_selection).pack(side="left", padx=6, pady=6)

        # Saved selections
        sv = tk.Frame(master, bd=1, relief="groove"); sv.pack(padx=8, pady=6, fill="x")
        tk.Label(sv, text="Saved selections", font=self.font).grid(row=0, column=0, columnspan=5, pady=2)
        tk.Label(sv, text="Name:").grid(row=1, column=0, sticky="e", padx=4)
        tk.Entry(sv, textvariable=self.save_name_var, width=20).grid(row=1, column=1, padx=4)
        tk.Button(sv, text="Save", width=10, command=self.save_sel).grid(row=1, column=2, padx=4)
        tk.Button(sv, text="Load", width=10, command=self.load_sel).grid(row=1, column=3, padx=4)
        tk.Button(sv, text="Delete", width=10, command=self.del_sel).grid(row=1, column=4, padx=4)
        tk.Button(sv, text="List", width=10, command=self.list_sel).grid(row=2, column=1, columnspan=2, pady=6)
        tk.Button(sv, text="Load last", width=10, command=self.load_last).grid(row=2, column=3, columnspan=2, pady=6)

        # Move controls
        mv = tk.Frame(master, bd=1, relief="groove"); mv.pack(padx=8, pady=6)
        tk.Label(mv, text="Move (server-side VoxelManip)", font=self.font).grid(row=0, column=1, pady=2)
        tk.Button(mv, text="↑ North (−Z)", width=16, command=lambda:self.move(0,0,-self.step())).grid(row=1, column=1, padx=3, pady=3)
        tk.Button(mv, text="← West (−X)", width=16, command=lambda:self.move(-self.step(),0,0)).grid(row=2, column=0, padx=3, pady=3)
        tk.Button(mv, text="→ East (+X)", width=16, command=lambda:self.move(self.step(),0,0)).grid(row=2, column=2, padx=3, pady=3)
        tk.Button(mv, text="↓ South (+Z)", width=16, command=lambda:self.move(0,0,self.step())).grid(row=3, column=1, padx=3, pady=3)
        tk.Button(mv, text="Up (+Y)", width=16, command=lambda:self.move(0,self.step(),0)).grid(row=1, column=3, padx=6, pady=3)
        tk.Button(mv, text="Down (−Y)", width=16, command=lambda:self.move(0,-self.step(),0)).grid(row=3, column=3, padx=6, pady=3)

        # Rotate controls
        rot = tk.Frame(master, bd=1, relief="groove"); rot.pack(padx=8, pady=6, fill="x")
        tk.Label(rot, text="Rotate 90° around Y (server-side)", font=self.font).pack(pady=2)
        tk.Button(rot, text="⟲ Left (CCW)",  width=22, command=lambda:self.rotate('left')).pack(side="left", padx=10, pady=6)
        tk.Button(rot, text="⟳ Right (CW)",  width=22, command=lambda:self.rotate('right')).pack(side="left", padx=10, pady=6)

        self.footer = tk.Label(master, text="Sauvegardes côté serveur via ModStorage — v4", fg="#555")
        self.footer.pack(padx=8, pady=10, fill="x")

    # Helpers
    def step(self):
        try: return int(self.step_var.get().strip() or "1")
        except Exception: self.step_var.set("1"); return 1

    def inbox(self):  return os.path.join(self.world_var.get().strip(), "volumover_inbox")
    def outbox(self): return os.path.join(self.world_var.get().strip(), "volumover_outbox")

    def check_world(self):
        inbox, outbox = self.inbox(), self.outbox()
        ok = os.path.isdir(inbox) and os.path.isdir(outbox)
        self.status.config(text=("Ready" if ok else "Not ready"), fg=("green" if ok else "red"))
        if not ok:
            tkMessageBox.showwarning("World path", "Répertoire non prêt. Installe/active le mod serveur et lance le monde.")
        return ok

    def send_cmd(self, cmd):
        if not self.check_world(): return None
        cmd_id = cmd.get("id") or str(uuid.uuid4()); cmd["id"] = cmd_id
        path = os.path.join(self.inbox(), cmd_id + ".json")
        try:
            with open(path, "wb") as f: f.write(json_dump(cmd))
        except Exception as e:
            tkMessageBox.showerror("Écriture impossible", str(e)); return None
        ack_path = os.path.join(self.outbox(), cmd_id + ".json")
        t0 = time.time()
        while True:
            if os.path.exists(ack_path):
                try:
                    with open(ack_path, "rb") as f: ack = json.load(f)
                    os.remove(ack_path)
                except Exception as e:
                    tkMessageBox.showerror("ACK invalide", str(e)); return None
                return ack
            if time.time() - t0 > 10.0:
                tkMessageBox.showwarning("Timeout", "Pas de réponse du serveur (10s)."); return None
            self.master.update(); time.sleep(0.05)

    # Corner ops
    def corner(self, idx):
        actor = self.actor_var.get().strip()
        if not actor:
            tkMessageBox.showwarning("Joueur manquant", "Renseigne le nom du joueur.")
            return
        op = "corner1" if idx == 1 else "corner2"
        ack = self.send_cmd({"actor":actor, "op":op})
        if ack is None: return
        if ack.get("ok"):
            self.status.config(text="Corner %d OK" % idx, fg="green")
        else:
            self.status.config(text="Corner %d ERR" % idx, fg="red")
            tkMessageBox.showerror("Corner %d" % idx, ack.get("error"))

    def show_selection(self):
        actor = self.actor_var.get().strip()
        if not actor:
            tkMessageBox.showwarning("Joueur manquant", "Renseigne le nom du joueur.")
            return
        ack = self.send_cmd({"actor":actor, "op":"show"})
        if ack is None: return
        if ack.get("ok"):
            self.status.config(text="Show OK", fg="green")
        else:
            self.status.config(text="Show ERR", fg="red"); tkMessageBox.showerror("Show selection", ack.get("error"))

    # Saved selections
    def save_sel(self):
        actor = self.actor_var.get().strip()
        name = self.save_name_var.get().strip()
        if not actor or not name:
            tkMessageBox.showwarning("Champs manquants", "Renseigne Actor et Name.")
            return
        ack = self.send_cmd({"actor":actor, "op":"save", "args":{"name":name}})
        if ack is None: return
        if ack.get("ok"): self.status.config(text="Saved '%s'" % name, fg="green")
        else: self.status.config(text="Save ERR", fg="red"); tkMessageBox.showerror("Save", ack.get("error"))

    def load_sel(self):
        actor = self.actor_var.get().strip()
        name = self.save_name_var.get().strip()
        if not actor or not name:
            tkMessageBox.showwarning("Champs manquants", "Renseigne Actor et Name.")
            return
        ack = self.send_cmd({"actor":actor, "op":"load", "args":{"name":name}})
        if ack is None: return
        if ack.get("ok"): self.status.config(text="Loaded '%s'" % name, fg="green")
        else: self.status.config(text="Load ERR", fg="red"); tkMessageBox.showerror("Load", ack.get("error"))

    def del_sel(self):
        actor = self.actor_var.get().strip()
        name = self.save_name_var.get().strip()
        if not actor or not name:
            tkMessageBox.showwarning("Champs manquants", "Renseigne Actor et Name.")
            return
        if tkMessageBox.askyesno("Delete", "Supprimer '%s' ?" % name):
            ack = self.send_cmd({"actor":actor, "op":"delete", "args":{"name":name}})
            if ack is None: return
            if ack.get("ok"): self.status.config(text="Deleted '%s'" % name, fg="green")
            else: self.status.config(text="Delete ERR", fg="red"); tkMessageBox.showerror("Delete", ack.get("error"))

    def list_sel(self):
        actor = self.actor_var.get().strip()
        if not actor:
            tkMessageBox.showwarning("Joueur manquant", "Renseigne Actor.")
            return
        ack = self.send_cmd({"actor":actor, "op":"list"})
        if ack is None: return
        if ack.get("ok"):
            names = ack.get("result", {}).get("names", []) if isinstance(ack.get("result"), dict) else []
            msg = "Aucune sauvegarde." if not names else "Sauvegardes:\n- " + "\n- ".join(names)
            tkMessageBox.showinfo("Saved selections", msg)
            self.status.config(text="List OK", fg="green")
        else:
            self.status.config(text="List ERR", fg="red"); tkMessageBox.showerror("List", ack.get("error"))

    def load_last(self):
        actor = self.actor_var.get().strip()
        if not actor:
            tkMessageBox.showwarning("Joueur manquant", "Renseigne Actor.")
            return
        ack = self.send_cmd({"actor":actor, "op":"load_last"})
        if ack is None: return
        if ack.get("ok"): self.status.config(text="Loaded last", fg="green")
        else: self.status.config(text="Load last ERR", fg="red"); tkMessageBox.showerror("Load last", ack.get("error"))

    # Move / Rotate
    def move(self, dx, dy, dz):
        actor = self.actor_var.get().strip()
        if not actor:
            tkMessageBox.showwarning("Joueur manquant", "Renseigne le nom du joueur.")
            return
        ack = self.send_cmd({"actor":actor, "op":"move", "args":{"dx":dx,"dy":dy,"dz":dz}})
        if ack is None: return
        if ack.get("ok"): self.status.config(text="Move OK", fg="green")
        else: self.status.config(text="Move ERR", fg="red"); tkMessageBox.showerror("Move", ack.get("error"))

    def rotate(self, dirn):
        actor = self.actor_var.get().strip()
        if not actor:
            tkMessageBox.showwarning("Joueur manquant", "Renseigne le nom du joueur.")
            return
        pivot = self.pivot_var.get().strip() or "center"
        ack = self.send_cmd({"actor":actor, "op":"rot", "args":{"dir":dirn, "pivot":pivot}})
        if ack is None: return
        if ack.get("ok"): self.status.config(text="Rotate OK", fg="green")
        else: self.status.config(text="Rotate ERR", fg="red"); tkMessageBox.showerror("Rotate", ack.get("error"))

def main():
    root = tk.Tk(); root.resizable(False, False); App(root); root.mainloop()
if __name__ == "__main__": main()
