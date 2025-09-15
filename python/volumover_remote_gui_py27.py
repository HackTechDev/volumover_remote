# -*- coding: utf-8 -*-
from __future__ import print_function
import Tkinter as tk
import tkMessageBox
import tkFont
import os, time, json, uuid

def json_dump(obj):
    return json.dumps(obj, separators=(',',':'))

class App(object):
    def __init__(self, master):
        self.master = master
        master.title("VoluMover Remote — VoxelManip control (Py2.7)")
        self.font = tkFont.Font(size=10)
        self.world_var = tk.StringVar(value="")
        self.actor_var = tk.StringVar(value="singleplayer")
        self.step_var  = tk.StringVar(value="1")
        self.pivot_var = tk.StringVar(value="center")

        top = tk.Frame(master); top.pack(padx=8, pady=6, fill="x")
        tk.Label(top, text="World path:").pack(side="left")
        tk.Entry(top, textvariable=self.world_var, width=48).pack(side="left", padx=6)
        tk.Button(top, text="Check", command=self.check_world).pack(side="left")
        self.status = tk.Label(top, text="Idle", fg="#555"); self.status.pack(side="left", padx=8)

        who = tk.Frame(master); who.pack(padx=8, pady=6, fill="x")
        tk.Label(who, text="Actor (player name):").pack(side="left")
        tk.Entry(who, textvariable=self.actor_var, width=24).pack(side="left", padx=6)
        tk.Label(who, text="Step:").pack(side="left")
        tk.Entry(who, textvariable=self.step_var, width=6).pack(side="left", padx=6)
        tk.Label(who, text="Pivot:").pack(side="left")
        tk.OptionMenu(who, self.pivot_var, "center", "min").pack(side="left")

        mv = tk.Frame(master, bd=1, relief="groove"); mv.pack(padx=8, pady=6)
        tk.Label(mv, text="Move (server-side VoxelManip)", font=self.font).grid(row=0, column=1, pady=2)
        tk.Button(mv, text="↑ North (−Z)", width=16, command=lambda:self.move(0,0,-self.step())).grid(row=1, column=1, padx=3, pady=3)
        tk.Button(mv, text="← West (−X)", width=16, command=lambda:self.move(-self.step(),0,0)).grid(row=2, column=0, padx=3, pady=3)
        tk.Button(mv, text="→ East (+X)", width=16, command=lambda:self.move(self.step(),0,0)).grid(row=2, column=2, padx=3, pady=3)
        tk.Button(mv, text="↓ South (+Z)", width=16, command=lambda:self.move(0,0,self.step())).grid(row=3, column=1, padx=3, pady=3)
        tk.Button(mv, text="Up (+Y)", width=16, command=lambda:self.move(0,self.step(),0)).grid(row=1, column=3, padx=6, pady=3)
        tk.Button(mv, text="Down (−Y)", width=16, command=lambda:self.move(0,-self.step(),0)).grid(row=3, column=3, padx=6, pady=3)

        rot = tk.Frame(master, bd=1, relief="groove"); rot.pack(padx=8, pady=6, fill="x")
        tk.Label(rot, text="Rotate 90° around Y (server-side)", font=self.font).pack(pady=2)
        tk.Button(rot, text="⟲ Left (CCW)",  width=22, command=lambda:self.rotate('left')).pack(side="left", padx=10, pady=6)
        tk.Button(rot, text="⟳ Right (CW)",  width=22, command=lambda:self.rotate('right')).pack(side="left", padx=10, pady=6)

        self.footer = tk.Label(master, text="Définis les coins en jeu: /corner_volume_1 puis /corner_volume_2 — Mod: volumover_remote", fg="#555")
        self.footer.pack(padx=8, pady=10, fill="x")

    def step(self):
        try: return int(self.step_var.get().strip() or "1")
        except Exception: self.step_var.set("1"); return 1

    def inbox(self):
        return os.path.join(self.world_var.get().strip(), "volumover_inbox")
    def outbox(self):
        return os.path.join(self.world_var.get().strip(), "volumover_outbox")

    def check_world(self):
        inbox, outbox = self.inbox(), self.outbox()
        ok = os.path.isdir(inbox) and os.path.isdir(outbox)
        self.status.config(text=("Ready" if ok else "Not ready"), fg=("green" if ok else "red"))
        if not ok:
            tkMessageBox.showwarning("World path", "Répertoire non prêt. Installe le mod côté serveur et lance le monde.")
        return ok

    def send_cmd(self, cmd):
        if not self.check_world(): return None
        import uuid, time
        cmd_id = cmd.get("id") or str(uuid.uuid4())
        cmd["id"] = cmd_id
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

    def move(self, dx, dy, dz):
        actor = self.actor_var.get().strip()
        if not actor: tkMessageBox.showwarning("Joueur manquant", "Renseigne le nom du joueur."); return
        ack = self.send_cmd({"actor":actor, "op":"move", "args":{"dx":dx,"dy":dy,"dz":dz}})
        if ack is None: return
        if ack.get("ok"): self.status.config(text="Move OK", fg="green")
        else: self.status.config(text="Move ERR", fg="red"); tkMessageBox.showerror("Move", ack.get("error"))

    def rotate(self, dirn):
        actor = self.actor_var.get().strip()
        if not actor: tkMessageBox.showwarning("Joueur manquant", "Renseigne le nom du joueur."); return
        pivot = self.pivot_var.get().strip() or "center"
        ack = self.send_cmd({"actor":actor, "op":"rot", "args":{"dir":dirn, "pivot":pivot}})
        if ack is None: return
        if ack.get("ok"): self.status.config(text="Rotate OK", fg="green")
        else: self.status.config(text="Rotate ERR", fg="red"); tkMessageBox.showerror("Rotate", ack.get("error"))

def main():
    root = tk.Tk(); root.resizable(False, False); App(root); root.mainloop()
if __name__ == "__main__": main()
