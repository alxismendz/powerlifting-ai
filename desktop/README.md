# Panel de escritorio

Aplicación de escritorio (Tkinter + matplotlib, sin dependencias nuevas) que se ejecuta en
la laptop del servidor. **Solo lee** (abre la base en modo solo lectura y consulta el servidor),
salvo el botón **Editar deportista**, descrito abajo.

Pestañas:

* **Estado y recursos:** servidor en línea o no, modelo, PID, teléfonos conectados,
  autenticación; sesiones en curso, de hoy y totales; CPU y memoria de la laptop y del proceso
  del servidor (gráfico de los últimos 6 minutos), batería y plan de energía.
* **Sesiones:** todas las sesiones (filtro por ejercicio) con repeticiones, estado del conteo,
  FPS, detección de pose, tiempos (JPEG, red, servidor) y "no cumple". Al elegir una: cada
  repetición con sus reglas (valor, umbral, resultado) y, si se grabaron los puntos, el ángulo
  del contador con las repeticiones marcadas.
* **Deportistas y dispositivos:** usuarios con sus sesiones y repeticiones por ejercicio;
  teléfonos con su versión de la app y última conexión. (La app aún no registra deportistas:
  todo se guarda con el usuario local.)
* **Editar deportista** (pestaña Deportistas, botón o doble clic): corrige nombre, apellido,
  correo, teléfono, sexo, fecha de nacimiento, estatura, último peso, modalidad y club de una
  cuenta (del "Usuario local", solo el nombre). Valida con las mismas reglas del registro de la
  app. Antes de cada cambio guarda una copia completa de la base en
  `<carpeta de la base>\copias_panel\` y anota el valor anterior y el nuevo en
  `logs\ediciones_panel.log`. No toca contraseñas, tokens ni sesiones. No hace falta reiniciar
  el servidor. Código: `desktop/panel/edicion.py`.
* **Registro del servidor:** últimas líneas de `logs/backend.log`, con errores y avisos resaltados.

Se actualiza cada 3 s.

## Uso

```bat
scripts\run_panel.bat                         :: usa data\powerlifting.db
scripts\run_panel.bat data\pruebas_etapa6.db  :: base de prueba
```

o, con el entorno del backend:

```bat
backend\.venv\Scripts\python -m desktop.panel --db data\pruebas_etapa6.db
```

Opciones: `--servidor` (por defecto `http://127.0.0.1:8000`), `--datasets` (grabaciones),
`--logs` y `--captura salida.png` (guarda una imagen de cada pestaña y cierra).

Pruebas: `backend\.venv\Scripts\python -m pytest desktop\tests`.
