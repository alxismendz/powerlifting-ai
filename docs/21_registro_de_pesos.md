# 21. Registro de pesos (complemento)

> Complemento **fuera del alcance de la tesis**. Vive en la rama
> `registro-pesos/progreso-cargas`; la rama `etapa-6/continuacion` queda como
> la versión original. No usa la cámara ni el motor de evaluación técnica.

## Qué hace

El deportista anota, después de entrenar, las cargas con las que trabajó:

| Campo | Obligatorio | Rango aceptado (solo descarta errores de escritura) |
|---|---|---|
| Ejercicio | sí | sentadilla, press de banca, peso muerto |
| Peso (kg) | sí | mayor que 0 y hasta 600 |
| Series | sí (1 por defecto) | 1 a 20 |
| Repeticiones | sí | 1 a 50 |
| RPE | no | 1 a 10 |
| Fecha | sí (hoy por defecto) | no futura |
| Notas | no | hasta 200 caracteres |

La app muestra, por ejercicio, una gráfica con la **carga máxima de cada día**
y el **1RM estimado**, la mejor carga, el mejor 1RM estimado y el cambio de la
carga máxima entre el primer y el último día registrados.

## 1RM estimado

Fórmula de Epley (1985): `kg × (1 + repeticiones / 30)`; con 1 repetición es
el propio peso. Solo se calcula con series de hasta 10 repeticiones, porque
las ecuaciones de predicción pierden precisión con muchas repeticiones
(LeSuer et al., 1997). Es una estimación, no un intento máximo real. No se
calcula tendencia estadística ni proyección.

## Servidor

* Tabla nueva `training_loads` (no modifica ninguna existente; se crea sola al
  arrancar el servidor, sin tocar los datos que ya hay).
* `POST /api/v1/loads`, `GET /api/v1/loads`, `GET /api/v1/loads/summary`,
  `DELETE /api/v1/loads/{id}`.
* Privacidad: cada deportista ve y borra solo lo suyo. El administrador puede
  consultar a cualquiera con `?user_id=`. Al eliminar la cuenta se borra
  también su registro de pesos.
* Cálculos en `backend/core/cargas.py` (solo biblioteca estándar).

## Volver a la versión original

Cambiar de rama a `etapa-6/continuacion`, reiniciar el servidor e instalar el
APK de esa rama. La tabla `training_loads` queda en la base sin usarse y no
afecta al resto del sistema.

## Referencias

* Epley, B. (1985). *Poundage chart*. Boyd Epley Workout. Lincoln, NE.
* LeSuer, D. A., McCormick, J. H., Mayhew, J. L., Wasserstein, R. L., &
  Arnold, M. D. (1997). The accuracy of prediction equations for estimating
  1-RM performance in the bench press, squat, and deadlift. *Journal of
  Strength and Conditioning Research, 11*(4), 211–213.
