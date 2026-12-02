"""Herramientas de calibración y evaluación con datasets públicos (etapa 7).

Nada de este paquete se usa durante el streaming en vivo: son utilidades
fuera de línea que reutilizan exactamente los mismos componentes del sistema
(modelo de pose, ``LandmarkSmoother``, módulos de ejercicio y
``RepetitionCounter``) para medirlos frente a anotaciones públicas.

Flujo:

1. ``cache``: se ejecuta el modelo de pose UNA vez por video y se guardan los
   puntos clave crudos (sin filtrar) en ``raw_landmarks.jsonl``.
2. ``metrics``: PCK, error angular, temblor, retraso, conteo, P/R/F1.
3. Los scripts de ``scripts/calibration/`` reproducen el filtro, el contador y
   las variables sobre esa caché con distintos parámetros, sin volver a
   ejecutar el modelo.
"""
