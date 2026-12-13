"""Panel de escritorio de Powerlifting AI (se ejecuta en la laptop del servidor).

Muestra el estado del servidor, las sesiones (en curso y anteriores) con sus
repeticiones y veredictos, los deportistas y dispositivos registrados, los
recursos de la laptop y el registro del servidor. Solo lee, salvo la opción
"Editar deportista" (ver ``edicion.py``), que corrige datos de una cuenta con
copia previa de la base y registro de cada cambio.
"""
from __future__ import annotations

import argparse
import queue
import sqlite3
import threading
import time
import tkinter as tk
from collections import deque
from datetime import datetime
from pathlib import Path
from tkinter import messagebox, ttk

from matplotlib.backends.backend_tkagg import FigureCanvasTkAgg
from matplotlib.figure import Figure

from . import progreso
from .edicion import CAMPOS, EditorDeportistas, ErrorEdicion
from .datos import EJERCICIOS, SENAL, BaseDatos, hora_local, inicio_grabacion, senal_grabada
from .sistema import MonitorRecursos, conexiones, consultar_json, plan_energia

FONDO, SUPERFICIE, ELEVADA = "#101827", "#1D2A3C", "#263449"
TEXTO, SECUNDARIO = "#F8FAFC", "#AAB8C8"
ACENTO, ADVERTENCIA, ERROR, AZUL = "#13B8A6", "#E9B949", "#EF6461", "#2979FF"
ESTADOS = {"cumple": "✓ cumple", "no_cumple": "✗ no cumple", "no_evaluable": "– no evaluable",
           "no_configurado": "· sin umbral"}
REFRESCO_MS = 3000


def _fmt(v, dec=1, sufijo=""):
    return "—" if v is None else f"{v:.{dec}f}{sufijo}"


class Panel(tk.Tk):
    def __init__(self, db: Path, servidor: str, datasets: Path, logs: Path, informes: Path | None = None) -> None:
        super().__init__()
        self.informes = informes or Path(db).resolve().parents[1] / "informes" / "progreso"
        self.db, self.servidor, self.datasets, self.logs = BaseDatos(db), servidor.rstrip("/"), datasets, logs
        self.editor = EditorDeportistas(db, logs)
        self.puerto = int(self.servidor.rsplit(":", 1)[1]) if self.servidor.count(":") >= 2 else 8000
        self.title("Powerlifting AI — Panel del servidor")
        self.geometry("1320x820")
        self.minsize(1100, 680)
        self.configure(bg=FONDO)
        self._estilos()
        self.cola: queue.Queue = queue.Queue()
        self.monitor = MonitorRecursos()
        self.historial = {k: deque(maxlen=120) for k in ("t", "cpu", "cpu_srv", "ram")}
        self._plan, self._plan_t = "—", 0.0
        self._sesiones: dict[str, object] = {}
        self._vivo = True
        self._construir()
        self.protocol("WM_DELETE_WINDOW", self._cerrar)
        threading.Thread(target=self._recolector, daemon=True).start()
        self.after(300, self._procesar_cola)
        self._cargar_sesiones()
        self._cargar_deportistas()

    # ------------------------------------------------------------------ estilo
    def _estilos(self) -> None:
        s = ttk.Style(self)
        s.theme_use("clam")
        base = {"background": FONDO, "foreground": TEXTO, "font": ("Segoe UI", 10)}
        s.configure(".", **base, fieldbackground=SUPERFICIE, bordercolor=ELEVADA)
        s.configure("TFrame", background=FONDO)
        s.configure("Tarjeta.TFrame", background=SUPERFICIE)
        s.configure("TLabel", background=FONDO, foreground=TEXTO)
        s.configure("Tarjeta.TLabel", background=SUPERFICIE, foreground=TEXTO)
        s.configure("Sec.TLabel", background=SUPERFICIE, foreground=SECUNDARIO, font=("Segoe UI", 9))
        s.configure("SecFondo.TLabel", background=FONDO, foreground=SECUNDARIO, font=("Segoe UI", 9))
        s.configure("Valor.TLabel", background=SUPERFICIE, foreground=TEXTO, font=("Segoe UI Semibold", 20))
        s.configure("Titulo.TLabel", background=FONDO, foreground=TEXTO, font=("Segoe UI Semibold", 16))
        s.configure("Seccion.TLabel", background=FONDO, foreground=TEXTO, font=("Segoe UI Semibold", 12))
        s.configure("TNotebook", background=FONDO, borderwidth=0)
        s.configure("TNotebook.Tab", background=SUPERFICIE, foreground=SECUNDARIO, padding=(16, 7),
                    font=("Segoe UI Semibold", 10))
        s.map("TNotebook.Tab", background=[("selected", ELEVADA)], foreground=[("selected", TEXTO)])
        s.configure("Treeview", background=SUPERFICIE, fieldbackground=SUPERFICIE, foreground=TEXTO,
                    rowheight=26, borderwidth=0)
        s.configure("Treeview.Heading", background=ELEVADA, foreground=SECUNDARIO, font=("Segoe UI Semibold", 9))
        s.map("Treeview", background=[("selected", AZUL)])
        s.configure("TCombobox", fieldbackground=SUPERFICIE, background=ELEVADA, foreground=TEXTO)
        s.map("TCombobox", fieldbackground=[("readonly", SUPERFICIE)], foreground=[("readonly", TEXTO)],
              selectbackground=[("readonly", SUPERFICIE)], selectforeground=[("readonly", TEXTO)])
        s.configure("TButton", background=ELEVADA, foreground=TEXTO, padding=(10, 5))
        s.map("TButton", background=[("active", AZUL)])

    # ------------------------------------------------------------------ estructura
    def _construir(self) -> None:
        cab = ttk.Frame(self, padding=(18, 12, 18, 6))
        cab.pack(fill="x")
        ttk.Label(cab, text="Powerlifting AI · Panel del servidor", style="Titulo.TLabel").pack(side="left")
        self.lbl_estado = tk.Label(cab, text="● Conectando…", bg=FONDO, fg=SECUNDARIO, font=("Segoe UI Semibold", 11))
        self.lbl_estado.pack(side="right")
        self.lbl_detalle = ttk.Label(self, text="", style="SecFondo.TLabel", padding=(18, 0, 18, 6))
        self.lbl_detalle.pack(fill="x")
        nb = self.nb = ttk.Notebook(self)
        nb.pack(fill="both", expand=True, padx=14, pady=(0, 14))
        self.tab_estado, self.tab_ses, self.tab_dep, self.tab_prog, self.tab_log = (
            ttk.Frame(nb, padding=10) for _ in range(5))
        for f, t in ((self.tab_estado, "Estado y recursos"), (self.tab_ses, "Sesiones"),
                     (self.tab_dep, "Deportistas y dispositivos"), (self.tab_prog, "Progreso"),
                     (self.tab_log, "Registro del servidor")):
            nb.add(f, text=t)
        self._tab_estado()
        self._tab_sesiones()
        self._tab_deportistas()
        self._tab_progreso()
        self._tab_registro()

    def _tarjeta(self, padre, titulo: str) -> ttk.Label:
        f = ttk.Frame(padre, style="Tarjeta.TFrame", padding=(14, 10))
        ttk.Label(f, text=titulo, style="Sec.TLabel").pack(anchor="w")
        v = ttk.Label(f, text="—", style="Valor.TLabel")
        v.pack(anchor="w")
        f.pack(side="left", fill="x", expand=True, padx=5)
        return v

    def _tab_estado(self) -> None:
        fila = ttk.Frame(self.tab_estado)
        fila.pack(fill="x")
        self.v_activas = self._tarjeta(fila, "Sesiones en curso")
        self.v_hoy = self._tarjeta(fila, "Sesiones hoy")
        self.v_reps = self._tarjeta(fila, "Repeticiones hoy")
        self.v_total = self._tarjeta(fila, "Sesiones totales")
        self.v_cpu = self._tarjeta(fila, "CPU de la laptop")
        self.v_ram = self._tarjeta(fila, "Memoria de la laptop")
        cuerpo = ttk.Frame(self.tab_estado)
        cuerpo.pack(fill="both", expand=True, pady=(10, 0))
        izq = ttk.Frame(cuerpo)
        izq.pack(side="left", fill="both", expand=True)
        ttk.Label(izq, text="Recursos (últimos 6 minutos)", style="Seccion.TLabel").pack(anchor="w", padx=5)
        self.fig_rec = Figure(figsize=(6.4, 3.2), dpi=100, facecolor=FONDO)
        self.ax_rec = self.fig_rec.add_subplot(111)
        self.canvas_rec = FigureCanvasTkAgg(self.fig_rec, master=izq)
        self.canvas_rec.get_tk_widget().pack(fill="both", expand=True)
        self.lbl_recursos = ttk.Label(izq, text="", style="SecFondo.TLabel", padding=(5, 4))
        self.lbl_recursos.pack(anchor="w")
        der = ttk.Frame(cuerpo, padding=(14, 0, 0, 0))
        der.pack(side="left", fill="both", expand=True)
        ttk.Label(der, text="Servidor y conexiones", style="Seccion.TLabel").pack(anchor="w")
        self.txt_servidor = tk.Text(der, height=11, bg=SUPERFICIE, fg=TEXTO, relief="flat", font=("Consolas", 10),
                                    padx=10, pady=8, wrap="word")
        self.txt_servidor.pack(fill="x", pady=(4, 10))
        ttk.Label(der, text="Sesiones en curso", style="Seccion.TLabel").pack(anchor="w")
        self.tree_activas = self._arbol(der, (("ej", "Ejercicio", 120), ("disp", "Dispositivo", 140),
                                              ("ini", "Inicio", 90), ("dur", "Duración", 80)), alto=5)

    def _arbol(self, padre, columnas, alto=12, expandir=False):
        marco = ttk.Frame(padre)
        marco.pack(fill="both", expand=expandir)
        t = ttk.Treeview(marco, columns=[c[0] for c in columnas], show="headings", height=alto)
        for clave, titulo, ancho in columnas:
            t.heading(clave, text=titulo)
            t.column(clave, width=ancho, anchor="center" if ancho < 120 else "w")
        barra = ttk.Scrollbar(marco, orient="vertical", command=t.yview)
        t.configure(yscrollcommand=barra.set)
        t.pack(side="left", fill="both", expand=True)
        barra.pack(side="right", fill="y")
        t.tag_configure("alerta", foreground=ADVERTENCIA)
        t.tag_configure("mal", foreground=ERROR)
        t.tag_configure("bien", foreground=ACENTO)
        return t

    def _tab_sesiones(self) -> None:
        barra = ttk.Frame(self.tab_ses)
        barra.pack(fill="x", pady=(0, 6))
        ttk.Label(barra, text="Ejercicio:").pack(side="left")
        self.filtro = ttk.Combobox(barra, state="readonly", width=18,
                                   values=["Todos"] + list(EJERCICIOS.values()))
        self.filtro.current(0)
        self.filtro.pack(side="left", padx=6)
        self.filtro.bind("<<ComboboxSelected>>", lambda _: self._cargar_sesiones())
        ttk.Button(barra, text="Actualizar", command=self._cargar_sesiones).pack(side="left")
        self.lbl_nses = ttk.Label(barra, text="", style="SecFondo.TLabel")
        self.lbl_nses.pack(side="right")
        cols = (("ini", "Inicio", 95), ("ej", "Ejercicio", 170), ("disp", "Dispositivo", 115),
                ("reps", "Reps", 50), ("conteo", "Conteo", 95), ("dur", "Duración", 70), ("fps", "FPS", 55),
                ("det", "Pose %", 65), ("jpeg", "JPEG ms", 70), ("rtt", "Red ms", 65), ("srv", "Servidor ms", 85),
                ("nc", "No cumple", 75), ("grab", "Puntos", 60))
        arriba = ttk.Frame(self.tab_ses)
        arriba.pack(fill="both", expand=True)
        self.tree_ses = self._arbol(arriba, cols, alto=11, expandir=True)
        self.tree_ses.bind("<<TreeviewSelect>>", lambda _: self._mostrar_detalle())
        abajo = ttk.Frame(self.tab_ses)
        abajo.pack(fill="both", expand=True, pady=(8, 0))
        izq = ttk.Frame(abajo)
        izq.pack(side="left", fill="both", expand=True)
        self.lbl_det = ttk.Label(izq, text="Selecciona una sesión para ver sus repeticiones.", style="Seccion.TLabel")
        self.lbl_det.pack(anchor="w")
        self.tree_reps = self._arbol(izq, (("rep", "Rep.", 45), ("dur", "Duración s", 80), ("regla", "Regla", 230),
                                           ("valor", "Valor", 80), ("umbral", "Umbral", 80), ("estado", "Resultado", 120)),
                                     alto=9, expandir=True)
        der = ttk.Frame(abajo, padding=(10, 0, 0, 0))
        der.pack(side="left", fill="both", expand=True)
        self.fig_ses = Figure(figsize=(5.6, 2.8), dpi=100, facecolor=FONDO)
        self.ax_ses = self.fig_ses.add_subplot(111)
        self.canvas_ses = FigureCanvasTkAgg(self.fig_ses, master=der)
        self.canvas_ses.get_tk_widget().pack(fill="both", expand=True)
        self._grafico_vacio(self.ax_ses, self.canvas_ses, "Señal del contador (si se grabaron los puntos)")

    def _tab_deportistas(self) -> None:
        ttk.Label(self.tab_dep, text="Deportistas", style="Seccion.TLabel").pack(anchor="w")
        self.tree_dep = self._arbol(self.tab_dep, (("nom", "Nombre", 160), ("correo", "Correo", 170),
                                                   ("tel", "Teléfono", 100), ("sexo", "Sexo", 80),
                                                   ("edad", "Edad", 45), ("est", "Estatura (cm)", 85),
                                                   ("peso", "Peso (kg)", 70), ("mod", "Modalidad", 75),
                                                   ("alta", "Alta", 85), ("ses", "Sesiones", 65),
                                                   ("reps", "Repeticiones", 85), ("ej", "Por ejercicio", 230),
                                                   ("ult", "Última sesión", 105)), alto=8)
        self.tree_dep.bind("<Double-1>", lambda _e: self._editar_deportista())
        barra = ttk.Frame(self.tab_dep)
        barra.pack(fill="x", pady=(6, 0))
        ttk.Button(barra, text="Editar deportista", command=self._editar_deportista).pack(side="left")
        ttk.Label(barra, style="SecFondo.TLabel", padding=(10, 0), text=(
            "Elige una fila (o haz doble clic) para corregir sus datos. Antes de cada cambio se guarda una copia "
            "de la base en copias_panel y el cambio queda anotado en logs\\ediciones_panel.log.")).pack(side="left")
        ttk.Label(self.tab_dep, style="SecFondo.TLabel", padding=(0, 4), wraplength=1200, text=(
            "Los deportistas crean su cuenta en la app (correo verificado) y cada análisis queda a su nombre. "
            "\"Usuario local\" agrupa las sesiones grabadas sin cuenta. Las contraseñas se guardan cifradas "
            "(Argon2id) y nunca se muestran. La categoría de peso y de edad se mostrará cuando se confirme la "
            "edición del reglamento.")).pack(anchor="w")
        ttk.Label(self.tab_dep, text="Dispositivos", style="Seccion.TLabel").pack(anchor="w", pady=(10, 0))
        self.tree_disp = self._arbol(self.tab_dep, (("id", "Identificador", 170), ("modelo", "Modelo", 150),
                                                    ("plat", "Plataforma", 90), ("ver", "Versión app", 95),
                                                    ("visto", "Última conexión", 120), ("ses", "Sesiones", 75)), alto=6)

    def _tab_progreso(self) -> None:
        barra = ttk.Frame(self.tab_prog)
        barra.pack(fill="x", pady=(0, 6))
        ttk.Label(barra, text="Deportista:").pack(side="left")
        self.sel_dep = ttk.Combobox(barra, state="readonly", width=32)
        self.sel_dep.pack(side="left", padx=6)
        self.sel_dep.bind("<<ComboboxSelected>>", lambda _: self._cargar_progreso())
        ttk.Label(barra, text="Ejercicio:").pack(side="left", padx=(10, 0))
        self.sel_ej_prog = ttk.Combobox(barra, state="readonly", width=18)
        self.sel_ej_prog.pack(side="left", padx=6)
        self.sel_ej_prog.bind("<<ComboboxSelected>>", lambda _: self._pintar_progreso())
        ttk.Button(barra, text="Actualizar", command=self._cargar_progreso).pack(side="left")
        ttk.Button(barra, text="Exportar PNG y CSV", command=self._exportar_progreso).pack(side="left", padx=6)
        self.lbl_export = ttk.Label(barra, text="", style="SecFondo.TLabel")
        self.lbl_export.pack(side="left", padx=6)
        cuerpo = ttk.Frame(self.tab_prog)
        cuerpo.pack(fill="both", expand=True)
        self.fig_prog = Figure(figsize=(8.4, 5.2), dpi=100, facecolor=FONDO)
        self.canvas_prog = FigureCanvasTkAgg(self.fig_prog, master=cuerpo)
        self.canvas_prog.get_tk_widget().pack(side="left", fill="both", expand=True)
        self.txt_prog = tk.Text(cuerpo, width=52, bg=SUPERFICIE, fg=TEXTO, relief="flat", font=("Segoe UI", 9),
                                padx=10, pady=8, wrap="word")
        self.txt_prog.pack(side="left", fill="y", padx=(10, 0))
        self._deps_prog: dict[str, str] = {}
        self._inf_prog: dict | None = None

    def _cargar_progreso(self) -> None:
        nombre = self.sel_dep.get()
        uid = self._deps_prog.get(nombre)
        if uid is None:
            return
        try:
            self._inf_prog = progreso.informe(self.db, uid)
        except Exception as exc:  # noqa: BLE001
            self._inf_prog = None
            self.lbl_export.configure(text=f"No se pudo calcular: {exc}")
            return
        ejs = [EJERCICIOS.get(e, e) for e in self._inf_prog["ejercicios"]]
        actual = self.sel_ej_prog.get()
        self.sel_ej_prog.configure(values=ejs)
        if ejs:
            self.sel_ej_prog.set(actual if actual in ejs else ejs[0])
        else:
            self.sel_ej_prog.set("")
        self._pintar_progreso()

    def _pintar_progreso(self) -> None:
        nombre = self.sel_ej_prog.get()
        clave = next((k for k, v in EJERCICIOS.items() if v == nombre), nombre)
        ej = (self._inf_prog or {}).get("ejercicios", {}).get(clave)
        progreso.dibujar(self.fig_prog, ej, nombre or "—")
        self.canvas_prog.draw_idle()
        self.txt_prog.delete("1.0", "end")
        self.txt_prog.insert("end", progreso.texto_resumen(ej) if ej else "Este deportista no tiene sesiones.")

    def _exportar_progreso(self) -> None:
        if not self._inf_prog or not self._inf_prog["ejercicios"]:
            self.lbl_export.configure(text="Nada que exportar")
            return
        try:
            archivos = progreso.exportar(self._inf_prog, self.sel_dep.get(), self.informes)
        except Exception as exc:  # noqa: BLE001
            self.lbl_export.configure(text=f"No se pudo exportar: {exc}")
            return
        self.lbl_export.configure(text=f"Guardado en {archivos[0].parent}")

    def _tab_registro(self) -> None:
        barra = ttk.Frame(self.tab_log)
        barra.pack(fill="x", pady=(0, 6))
        self.lbl_log = ttk.Label(barra, text="", style="SecFondo.TLabel")
        self.lbl_log.pack(side="left")
        self.txt_log = tk.Text(self.tab_log, bg=SUPERFICIE, fg=TEXTO, relief="flat", font=("Consolas", 9),
                               padx=10, pady=8, wrap="none")
        self.txt_log.pack(fill="both", expand=True)
        for tag, color in (("WARNING", ADVERTENCIA), ("ERROR", ERROR), ("stream", ACENTO)):
            self.txt_log.tag_configure(tag, foreground=color)

    # ------------------------------------------------------------------ datos en segundo plano
    def _recolector(self) -> None:
        while self._vivo:
            try:
                salud = consultar_json(f"{self.servidor}/api/v1/health")
                info = consultar_json(f"{self.servidor}/api/v1/info") if salud else None
                pid, remotas = conexiones(self.puerto)
                recursos = self.monitor.leer(pid)
                if time.time() - self._plan_t > 30:
                    self._plan, self._plan_t = plan_energia(), time.time()
                try:
                    resumen, error_db = self.db.resumen(), None
                except Exception as exc:  # noqa: BLE001
                    resumen, error_db = None, str(exc)
                lineas = self._cola_log()
                self.cola.put(("estado", salud, info, pid, remotas, recursos, resumen, error_db, lineas))
            except Exception as exc:  # noqa: BLE001
                self.cola.put(("fallo", str(exc)))
            for _ in range(REFRESCO_MS // 100):
                if not self._vivo:
                    return
                time.sleep(0.1)

    def _cola_log(self, n: int = 300) -> list[str]:
        f = self.logs / "backend.log"
        if not f.exists():
            return []
        with open(f, encoding="utf-8", errors="replace") as fh:
            return deque(fh, maxlen=n)  # type: ignore[return-value]

    def _procesar_cola(self) -> None:
        try:
            while True:
                msg = self.cola.get_nowait()
                if msg[0] == "estado":
                    self._pintar_estado(*msg[1:])
                else:
                    self.lbl_detalle.configure(text=f"Error del panel: {msg[1]}")
        except queue.Empty:
            pass
        if self._vivo:
            self.after(300, self._procesar_cola)

    # ------------------------------------------------------------------ pintar
    def _pintar_estado(self, salud, info, pid, remotas, rec, resumen, error_db, lineas) -> None:
        if salud and salud.get("status") == "ok":
            listo = (salud.get("model") or {}).get("ready")
            self.lbl_estado.configure(text="● Servidor en línea" + ("" if listo else " (modelo no listo)"),
                                      fg=ACENTO if listo else ADVERTENCIA)
        else:
            self.lbl_estado.configure(text="● Servidor sin respuesta", fg=ERROR)
        auth = (info or {}).get("auth_required")
        self.lbl_detalle.configure(text=(
            f"{self.servidor}  ·  PID {pid or '—'}  ·  base: {self.db.ruta}  ·  "
            + ("autenticación activa" if auth else "⚠ sin autenticación: usar solo en una red de confianza")))
        t = self.txt_servidor
        t.configure(state="normal")
        t.delete("1.0", "end")
        modelo = (salud or {}).get("model") or {}
        uptime = (salud or {}).get("uptime_s")
        filas = [
            ("Estado", "en línea" if salud else "sin respuesta"),
            ("Versión / protocolo", f"{(salud or {}).get('version', '—')} / {(salud or {}).get('protocol', '—')}"),
            ("Motor de pose", f"{(salud or {}).get('pose_backend', '—')} · {modelo.get('detail', '—')}"),
            ("Modelo listo", "sí" if modelo.get("ready") else "no"),
            ("Tiempo encendido", "—" if uptime is None else f"{uptime / 3600:.1f} h"),
            ("Proceso (PID)", str(pid or "—")),
            ("Teléfonos conectados", ", ".join(remotas) if remotas else "ninguno"),
            ("Autenticación", "activa" if auth else "NO (abierto en la red)"),
        ]
        for k, v in filas:
            t.insert("end", f"{k:<22}{v}\n")
        t.configure(state="disabled")
        # recursos
        h = self.historial
        h["t"].append(datetime.now())
        h["cpu"].append(rec.cpu_sistema)
        h["cpu_srv"].append(rec.cpu_servidor)
        h["ram"].append(rec.ram_sistema)
        self.v_cpu.configure(text=_fmt(rec.cpu_sistema, 0, " %"))
        self.v_ram.configure(text=_fmt(rec.ram_sistema, 0, " %"))
        energia = "—" if rec.conectada is None else ("conectada" if rec.conectada else "con batería")
        aviso = "  ⚠ con batería el servidor puede ir más lento" if rec.conectada is False else ""
        self.lbl_recursos.configure(text=(
            f"Servidor: CPU {_fmt(rec.cpu_servidor, 1, ' %')} · memoria {_fmt(rec.ram_servidor_mb, 0, ' MB')}   |   "
            f"Laptop: memoria total {_fmt(rec.ram_total_gb, 1, ' GB')} · energía {energia} "
            f"({_fmt(rec.bateria, 0, ' %')}) · plan {self._plan}{aviso}"))
        self._grafico_recursos()
        # resumen
        if resumen:
            self.v_activas.configure(text=str(len(resumen["activas"])))
            self.v_hoy.configure(text=str(resumen["hoy"]))
            self.v_reps.configure(text=str(resumen["repeticiones_hoy"]))
            self.v_total.configure(text=str(resumen["total"]))
            self.tree_activas.delete(*self.tree_activas.get_children())
            for s in resumen["activas"]:
                self.tree_activas.insert("", "end", values=(s.nombre_ejercicio, s.dispositivo, hora_local(s.inicio, "%H:%M:%S"),
                                                            _fmt(s.duracion_s, 0, " s")), tags=("bien",))
            ids_activas = {s.id for s in resumen["activas"]}
            if ids_activas or any(getattr(s, "activa", False) for s in self._sesiones.values()):
                self._cargar_sesiones(mantener=True)
        elif error_db:
            self.lbl_detalle.configure(text=f"No se puede leer la base: {error_db}")
        # registro
        self._pintar_log(lineas)

    def _grafico_recursos(self) -> None:
        ax, h = self.ax_rec, self.historial
        ax.clear()
        self._estilo_ejes(ax)
        xs = list(range(-len(h["t"]) + 1, 1))
        xs = [x * REFRESCO_MS / 1000 for x in xs]
        for clave, color, nombre in (("cpu", AZUL, "CPU laptop"), ("cpu_srv", ACENTO, "CPU servidor"),
                                     ("ram", ADVERTENCIA, "Memoria laptop")):
            ys = [float("nan") if v is None else v for v in h[clave]]
            ax.plot(xs, ys, color=color, lw=1.8, label=nombre)
        ax.set_ylim(0, 100)
        ax.set_ylabel("%", color=SECUNDARIO)
        ax.set_xlabel("segundos", color=SECUNDARIO)
        ax.legend(loc="upper left", facecolor=SUPERFICIE, edgecolor=ELEVADA, labelcolor=TEXTO, fontsize=8)
        self.fig_rec.tight_layout()
        self.canvas_rec.draw_idle()

    def _pintar_log(self, lineas: list[str]) -> None:
        t = self.txt_log
        abajo = not getattr(self, "_log_visto", False) or t.yview()[1] > 0.98
        self._log_visto = True
        t.configure(state="normal")
        t.delete("1.0", "end")
        avisos = errores = 0
        for ln in lineas:
            tag = ()
            if "| ERROR" in ln or "Traceback" in ln:
                tag, errores = ("ERROR",), errores + 1
            elif "| WARNING" in ln:
                tag, avisos = ("WARNING",), avisos + 1
            elif "| stream" in ln:
                tag = ("stream",)
            t.insert("end", ln if ln.endswith("\n") else ln + "\n", tag)
        t.configure(state="disabled")
        if abajo:
            t.see("end")
        self.lbl_log.configure(text=f"{self.logs / 'backend.log'}  ·  últimas {len(lineas)} líneas  ·  "
                                    f"{errores} errores  ·  {avisos} avisos  (se actualiza cada {REFRESCO_MS // 1000} s)")

    # ------------------------------------------------------------------ sesiones
    def _cargar_sesiones(self, mantener: bool = False) -> None:
        nombre = self.filtro.get()
        clave = next((k for k, v in EJERCICIOS.items() if v == nombre), None)
        try:
            sesiones = self.db.sesiones(ejercicio=clave)
        except Exception as exc:  # noqa: BLE001
            self.lbl_nses.configure(text=f"No se puede leer la base: {exc}")
            return
        sel = self.tree_ses.selection()
        self.tree_ses.delete(*self.tree_ses.get_children())
        self._sesiones = {s.id: s for s in sesiones}
        for s in sesiones:
            tag = "bien" if s.activa else ("alerta" if s.no_cumple else "")
            self.tree_ses.insert("", "end", iid=s.id, tags=(tag,) if tag else (), values=(
                hora_local(s.inicio), s.nombre_ejercicio + (" (en curso)" if s.activa else ""), s.dispositivo,
                "—" if s.repeticiones is None else s.repeticiones, s.conteo, _fmt(s.duracion_s, 0, " s"),
                _fmt(s.fps, 1), _fmt(None if s.deteccion is None else s.deteccion * 100, 0),
                _fmt(s.jpeg_ms, 0), _fmt(s.ida_vuelta_ms, 0), _fmt(s.servidor_ms, 1), s.no_cumple,
                "sí" if s.grabacion else "no"))
        self.lbl_nses.configure(text=f"{len(sesiones)} sesiones · las horas son de esta laptop")
        if mantener and sel and sel[0] in self._sesiones:
            self.tree_ses.selection_set(sel[0])

    def _mostrar_detalle(self) -> None:
        sel = self.tree_ses.selection()
        if not sel:
            return
        s = self._sesiones.get(sel[0])
        if s is None:
            return
        self.lbl_det.configure(text=f"{s.nombre_ejercicio} · {hora_local(s.inicio, '%d/%m/%Y %H:%M')} · "
                                    f"{'—' if s.repeticiones is None else s.repeticiones} repeticiones · conteo {s.conteo}")
        reps = self.db.repeticiones(s.id)
        self.tree_reps.delete(*self.tree_reps.get_children())
        for r in reps:
            dur = r["caracteristicas"].get("duration_s")
            for i, g in enumerate(r["reglas"]):
                estado = g.get("status", "")
                tag = {"cumple": "bien", "no_cumple": "mal", "no_evaluable": "alerta"}.get(estado)
                valor = g.get("value")
                umbral = g.get("threshold") if g.get("threshold") is not None else g.get("draft_reference")
                self.tree_reps.insert("", "end", tags=(tag,) if tag else (), values=(
                    r["indice"] if i == 0 else "", _fmt(dur, 2) if i == 0 else "", g.get("description") or g.get("rule_id"),
                    "—" if valor is None else f"{valor:.3g}", "—" if umbral is None else f"{umbral:.3g}",
                    ESTADOS.get(estado, estado)))
        if not reps:
            self.tree_reps.insert("", "end", values=("", "", "Sin repeticiones guardadas", "", "", ""))
        self._grafico_sesion(s, reps)

    def _grafico_sesion(self, s, reps) -> None:
        serie = senal_grabada(self.datasets, s.grabacion, s.ejercicio)
        if not serie:
            self._grafico_vacio(self.ax_ses, self.canvas_ses,
                                "Sin puntos grabados en esta sesión" if not s.grabacion else "No se encontró la grabación")
            return
        ax = self.ax_ses
        ax.clear()
        self._estilo_ejes(ax)
        ax.plot([p[0] for p in serie], [p[1] for p in serie], color=ACENTO, lw=1.4)
        t0 = inicio_grabacion(self.datasets, s.grabacion) or 0.0
        for r in reps:
            mal = any(g.get("status") == "no_cumple" for g in r["reglas"])
            ax.axvspan(r["inicio"] - t0, r["fin"] - t0, color=ERROR if mal else AZUL, alpha=0.18)
        nombre = {"knee_angle": "rodilla", "elbow_angle": "codo", "hip_angle": "cadera"}[SENAL.get(s.ejercicio, "knee_angle")]
        ax.set_title(f"Ángulo de {nombre} (°) · zonas = repeticiones (rojo: algún no cumple)", color=SECUNDARIO, fontsize=9)
        ax.set_xlabel("segundos", color=SECUNDARIO)
        self.fig_ses.tight_layout()
        self.canvas_ses.draw_idle()

    def _grafico_vacio(self, ax, canvas, texto: str) -> None:
        ax.clear()
        self._estilo_ejes(ax)
        ax.text(0.5, 0.5, texto, ha="center", va="center", color=SECUNDARIO, transform=ax.transAxes)
        ax.set_xticks([])
        ax.set_yticks([])
        canvas.draw_idle()

    @staticmethod
    def _estilo_ejes(ax) -> None:
        ax.set_facecolor(SUPERFICIE)
        for sp in ax.spines.values():
            sp.set_color(ELEVADA)
        ax.tick_params(colors=SECUNDARIO, labelsize=8)
        ax.grid(color=ELEVADA, lw=0.6)

    # ------------------------------------------------------------------ deportistas
    def _cargar_deportistas(self) -> None:
        self._refrescar_deportistas()
        self.after(30000, self._cargar_deportistas)

    def _refrescar_deportistas(self) -> None:
        try:
            dep, disp = self.db.deportistas(), self.db.dispositivos()
        except Exception:  # noqa: BLE001
            return
        elegido = self.tree_dep.selection()
        self.tree_dep.delete(*self.tree_dep.get_children())
        nombres: dict[str, str] = {}
        for d in dep:
            if d["sesiones"]:
                etiqueta = f"{d['nombre']} ({d['correo']})" if d["correo"] else d["nombre"]
                nombres[etiqueta] = d["id"]
        primera = not self._deps_prog
        self._deps_prog = nombres
        self.sel_dep.configure(values=list(nombres))
        if primera and nombres:
            self.sel_dep.set(next(iter(nombres)))
            self._cargar_progreso()
        for d in dep:
            por = ", ".join(f"{EJERCICIOS.get(k, k)}: {v}" for k, v in d["por_ejercicio"].items()) or "—"
            correo = d["correo"] or "(sin cuenta)"
            if d["cuenta"] and not d["verificado"]:
                correo += " (sin verificar)"
            self.tree_dep.insert("", "end", iid=d["id"], values=(
                d["nombre"], correo, d["telefono"] or "—", d["sexo"], d["edad"] if d["edad"] is not None else "—",
                _fmt(d["estatura"]), _fmt(d["peso"]), d["modalidad"], hora_local(d["alta"], "%d/%m/%Y"),
                d["sesiones"], d["repeticiones"], por, hora_local(d["ultima"])))
        if elegido and self.tree_dep.exists(elegido[0]):
            self.tree_dep.selection_set(elegido[0])
        self.tree_disp.delete(*self.tree_disp.get_children())
        for d in disp:
            self.tree_disp.insert("", "end", values=(d["id"], d["modelo"], d["plataforma"], d["version_app"],
                                                     hora_local(d["visto"]), d["sesiones"]))

    def _editar_deportista(self) -> None:
        sel = self.tree_dep.selection()
        if not sel:
            messagebox.showinfo("Editar deportista", "Primero elige un deportista de la lista.", parent=self)
            return
        user_id = sel[0]
        try:
            actual = self.editor.leer(user_id)
        except (ErrorEdicion, OSError) as e:
            messagebox.showerror("Editar deportista", str(e), parent=self)
            return
        campos = CAMPOS if actual["cuenta"] else {"nombre": "Nombre"}
        ven = tk.Toplevel(self, bg=FONDO)
        ven.title("Editar deportista")
        ven.transient(self)
        ven.resizable(False, False)
        marco = ttk.Frame(ven, padding=16)
        marco.pack(fill="both")
        titulo = f"{actual['nombre']} {actual.get('apellido') or ''}".strip()
        ttk.Label(marco, text=titulo, style="Seccion.TLabel").grid(row=0, column=0, columnspan=2, sticky="w")
        if not actual["cuenta"]:
            ttk.Label(marco, style="SecFondo.TLabel", text="Sin cuenta: solo se puede cambiar el nombre.").grid(
                row=1, column=0, columnspan=2, sticky="w")
        entradas: dict[str, tk.StringVar] = {}
        for i, (campo, etiqueta) in enumerate(campos.items(), start=2):
            ttk.Label(marco, text=etiqueta).grid(row=i, column=0, sticky="w", pady=3, padx=(0, 12))
            v = actual.get(campo)
            var = tk.StringVar(value="" if v is None else (f"{v:g}" if isinstance(v, float) else str(v)))
            entradas[campo] = var
            if campo in ("sexo", "modalidad"):
                w = ttk.Combobox(marco, textvariable=var, state="readonly", width=34,
                                 values=("F", "M") if campo == "sexo" else ("raw", "equipado"))
            else:
                w = ttk.Entry(marco, textvariable=var, width=36)
            w.grid(row=i, column=1, sticky="we", pady=3)
        fila = len(campos) + 2
        if actual["cuenta"]:
            ttk.Label(marco, style="SecFondo.TLabel", wraplength=420, text=(
                "El peso corrige el último registrado. La contraseña no se puede ver ni cambiar aquí: el "
                "deportista la cambia con \"Olvidé mi contraseña\" en la app.")).grid(
                row=fila, column=0, columnspan=2, sticky="w", pady=(8, 0))

        def guardar() -> None:
            try:
                r = self.editor.guardar(user_id, {c: v.get() for c, v in entradas.items()})
            except (ErrorEdicion, OSError, sqlite3.Error) as e:
                messagebox.showerror("No se guardó", str(e), parent=ven)
                return
            if not r.cambios:
                messagebox.showinfo("Editar deportista", "No cambiaste ningún dato.", parent=ven)
                return
            lineas = "\n".join(f"• {campos[c]}: {a if a is not None else '—'} → {d if d is not None else '—'}"
                               for c, (a, d) in r.cambios.items())
            messagebox.showinfo("Guardado", f"{lineas}\n\nCopia previa: {r.copia}", parent=ven)
            ven.destroy()
            self._refrescar_deportistas()

        botones = ttk.Frame(marco)
        botones.grid(row=fila + 1, column=0, columnspan=2, sticky="e", pady=(12, 0))
        ttk.Button(botones, text="Cancelar", command=ven.destroy).pack(side="right")
        ttk.Button(botones, text="Guardar", command=guardar).pack(side="right", padx=(0, 8))
        ven.grab_set()

    def _cerrar(self) -> None:
        self._vivo = False
        self.destroy()


def main(argv: list[str] | None = None) -> None:
    raiz = Path(__file__).resolve().parents[2]
    ap = argparse.ArgumentParser(description="Panel de escritorio de Powerlifting AI (solo lectura).")
    ap.add_argument("--db", type=Path, default=raiz / "data" / "powerlifting.db",
                    help="base de datos que usa el servidor (DATABASE_URL)")
    ap.add_argument("--servidor", default="http://127.0.0.1:8000")
    ap.add_argument("--datasets", type=Path, default=raiz / "datasets", help="carpeta de grabaciones (STORAGE_ROOT)")
    ap.add_argument("--logs", type=Path, default=raiz / "logs")
    ap.add_argument("--informes", type=Path, default=raiz / "informes" / "progreso",
                    help="carpeta donde se exportan los informes de progreso (PNG y CSV)")
    ap.add_argument("--captura", type=Path, help="guarda una captura de cada pestaña (<nombre>_N.png) y cierra")
    a = ap.parse_args(argv)
    try:
        import ctypes
        ctypes.windll.shcore.SetProcessDpiAwareness(1)
    except Exception:  # noqa: BLE001
        pass
    app = Panel(a.db, a.servidor, a.datasets, a.logs, a.informes)
    if a.captura:
        def capturar(i: int = 0) -> None:
            from PIL import ImageGrab
            if i >= len(app.nb.tabs()):
                app._cerrar()
                return
            app.nb.select(i)
            app.update()
            def foto() -> None:
                app.update()
                x, y = app.winfo_rootx(), app.winfo_rooty()
                ImageGrab.grab(bbox=(x, y, x + app.winfo_width(), y + app.winfo_height())).save(
                    a.captura.with_name(f"{a.captura.stem}_{i}{a.captura.suffix}"))
                capturar(i + 1)
            app.after(1200, foto)
        def seleccionar() -> None:
            hijos = app.tree_ses.get_children()
            if hijos:
                app.tree_ses.selection_set(hijos[0])
                app._mostrar_detalle()
        app.after(2500, seleccionar)
        app.after(9000, capturar)
    app.mainloop()


if __name__ == "__main__":
    main()
