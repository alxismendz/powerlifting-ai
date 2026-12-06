"""Detección de fases del movimiento y conteo de repeticiones.

* ``MotionDirection``: clasifica cada instante como excéntrico, concéntrico o
  estable según el signo de la velocidad de la señal (con una banda muerta
  para no reaccionar al ruido).
* ``RepetitionCounter``: máquina de estados con histéresis (dos umbrales).

Los umbrales NO están fijados en el código: se leen de la configuración de
cada ejercicio (``exercises/*/config.yaml``). Mientras sean ``null`` el conteo
queda desactivado; deben calibrarse experimentalmente (Capítulo III).
"""
from __future__ import annotations

from dataclasses import dataclass, field
from enum import Enum


class Phase(str, Enum):
    UNKNOWN = "desconocida"
    STABLE = "estable"
    ECCENTRIC = "excentrica"
    CONCENTRIC = "concentrica"


class MotionDirection:
    """``descending_is_eccentric``: True si al bajar la señal el músculo trabaja
    en excéntrico (p. ej., ángulo de rodilla en sentadilla)."""

    def __init__(self, deadband_per_s: float, descending_is_eccentric: bool = True) -> None:
        self.deadband = deadband_per_s
        self.descending_is_eccentric = descending_is_eccentric

    def classify(self, velocity: float | None) -> Phase:
        if velocity is None:
            return Phase.UNKNOWN
        if abs(velocity) <= self.deadband:
            return Phase.STABLE
        descending = velocity < 0
        if descending == self.descending_is_eccentric:
            return Phase.ECCENTRIC
        return Phase.CONCENTRIC


@dataclass
class Repetition:
    """Repetición completa.

    * ``start_t``: sale de la zona de reposo (cruce del umbral de reposo).
    * ``turn_t``: instante del valor más extremo (punto crítico).
    * ``end_t``: vuelve a la zona de reposo (cruce del umbral de reposo).
    * ``pre_samples``: muestras en reposo durante ``pre_window_s`` antes de
      ``start_t`` (posición inicial real, p. ej. rodillas bloqueadas).
    * ``post_samples``: muestras desde ``end_t`` durante ``post_window_s``
      (posición final real, bloqueo).
    """

    index: int
    start_t: float
    turn_t: float
    end_t: float
    extreme_value: float
    samples: list[dict] = field(default_factory=list)
    pre_samples: list[dict] = field(default_factory=list)
    post_samples: list[dict] = field(default_factory=list)

    @property
    def duration_s(self) -> float:
        return self.end_t - self.start_t


class CounterState(str, Enum):
    REST = "reposo"                  # posición inicial o entre repeticiones
    MOVING = "en_movimiento"         # salió del reposo, no ha alcanzado la zona crítica
    TURNED = "zona_critica"          # alcanzó la zona crítica, volviendo
    FINISHING = "bloqueo_final"      # volvió al reposo; se observa la posición final


class RepetitionCounter:
    """Cuenta repeticiones sobre una señal escalar con histéresis.

    ``rest_high=True`` (sentadilla, press): en reposo la señal es alta; una
    repetición = bajar de ``high`` -> cruzar ``low`` -> volver sobre ``high``.
    ``rest_high=False`` (peso muerto desde el suelo): en reposo la señal es
    baja; una repetición = superar ``low`` -> alcanzar ``high`` (bloqueo) ->
    volver por debajo de ``low``.

    Ventanas de observación (problema P1/E5): los fotogramas de los cruces de
    umbral no representan el bloqueo real. Por eso se guardan las muestras de
    reposo de los ``pre_window_s`` segundos anteriores al inicio y, tras volver
    al reposo, se sigue observando ``post_window_s`` segundos antes de entregar
    la repetición. Las ventanas solo delimitan dónde buscar la posición
    inicial y final (p. ej. el máximo del ángulo); no son criterios técnicos.
    La repetición se cuenta en el cruce (``count``) y se entrega completa al
    cerrar la ventana final, o antes si empieza la siguiente repetición.

    Espera inicial (``arm_s``): el contador solo se arma cuando la señal pasa
    ``arm_s`` segundos seguidos en la zona de reposo (persona quieta en la
    posición inicial). Antes de armarse no empieza ninguna repetición, para no
    contar los movimientos al colocarse. Un fotograma sin señal reinicia la
    espera. ``arm_s = 0`` desactiva la espera (comportamiento anterior).

    Inicio en reposo (``start_in_rest``): con ``True`` el contador no se arma
    hasta ver al menos una muestra en la zona de reposo, aunque ``arm_s`` sea
    0. Sirve para el peso muerto: si la persona entra de pie (señal fuera del
    reposo) y se agacha hasta la barra, ese acercamiento no se cuenta como
    repetición. Si el video ya empieza en la barra, se arma en la primera
    muestra y el conteo no cambia.

    Conteo en el bloqueo (``count_on_turn``): con ``True`` la repetición se
    cuenta en cuanto alcanza la zona crítica (para el peso muerto, el bloqueo
    de pie), sin esperar a que la señal vuelva al reposo. La repetición se
    sigue entregando completa al volver al reposo, con las mismas muestras de
    antes; si la sesión termina sin volver al reposo (la persona acaba la
    serie de pie con la barra), ``flush`` la entrega igualmente. Corrige la
    última repetición del peso muerto, que antes se perdía (2026-12-06).

    Mientras no está armado, ``state`` devuelve ``"esperando"``.
    """

    def __init__(
        self,
        high: float | None,
        low: float | None,
        rest_high: bool = True,
        min_duration_s: float = 0.0,
        pre_window_s: float = 0.0,
        post_window_s: float = 0.0,
        arm_s: float = 0.0,
        start_in_rest: bool = False,
        count_on_turn: bool = False,
    ) -> None:
        self.high = high
        self.low = low
        self.rest_high = rest_high
        self.min_duration_s = min_duration_s
        self.pre_window_s = pre_window_s
        self.post_window_s = post_window_s
        self.arm_s = arm_s
        self.start_in_rest = start_in_rest
        self.count_on_turn = count_on_turn
        self._counted_index: int | None = None  # contada en el bloqueo, aún sin entregar
        # Primer bloqueo de la repetición: instante en que entra en la zona
        # crítica y valor extremo durante la ventana posterior (para cerrar en
        # ``flush`` una serie que termina de pie sin incluir el tiempo de pie).
        self._deep_t: float | None = None
        self._early_extreme = 0.0
        self._early_turn_t = 0.0
        self._last_t = 0.0
        self._armed = arm_s <= 0 and not start_in_rest
        self._arm_since: float | None = None
        self.count = 0
        self.reps: list[Repetition] = []
        self._state = CounterState.REST
        self._start_t = 0.0
        self._turn_t = 0.0
        self._extreme = 0.0
        self._samples: list[dict] = []
        self._rest_buffer: list[dict] = []
        self._pending: Repetition | None = None

    @property
    def enabled(self) -> bool:
        return self.high is not None and self.low is not None and self.high > self.low

    @property
    def state(self) -> str:
        if self.enabled and not self._armed:
            return "esperando"
        return self._state.value

    @property
    def armed(self) -> bool:
        """False mientras dura la espera inicial."""
        return self._armed

    @property
    def pending(self) -> bool:
        return self._pending is not None

    def _away(self, v: float) -> bool:  # salió de la zona de reposo
        return v < self.high if self.rest_high else v > self.low  # type: ignore[operator]

    def _deep(self, v: float) -> bool:  # alcanzó la zona de inversión
        return v <= self.low if self.rest_high else v >= self.high  # type: ignore[operator]

    def _back(self, v: float) -> bool:  # volvió a la zona de reposo
        return v >= self.high if self.rest_high else v <= self.low  # type: ignore[operator]

    def _more_extreme(self, v: float) -> bool:
        return v < self._extreme if self.rest_high else v > self._extreme

    def _more_early(self, v: float) -> bool:
        return v < self._early_extreme if self.rest_high else v > self._early_extreme

    def _finalize(self) -> Repetition | None:
        rep, self._pending = self._pending, None
        if rep is not None:
            self.reps.append(rep)
        return rep

    def _close(self, t: float, sample: dict | None) -> Repetition:
        """Crea la repetición que acaba en ``t`` (ya contada o contándola ahora)."""
        if self._counted_index is None:
            self.count += 1
            index = self.count
        else:
            index, self._counted_index = self._counted_index, None
        pre = [s for s in self._rest_buffer if self._start_t - s["t"] <= self.pre_window_s]
        rep = Repetition(index, self._start_t, self._turn_t, t, self._extreme,
                         self._samples, pre, [sample] if sample is not None else [])
        self._rest_buffer = []
        return rep

    def flush(self) -> Repetition | None:
        """Entrega la repetición pendiente (fin de la sesión o del video).

        Con ``count_on_turn``, una repetición que ya alcanzó el bloqueo pero no
        volvió al reposo (fin de la serie de pie) también se entrega.
        """
        if self._state == CounterState.FINISHING:
            self._state = CounterState.REST
        elif self._state == CounterState.TURNED and self._counted_index is not None:
            # Fin de la serie de pie: la repetición se recorta al primer
            # bloqueo (hasta ``post_window_s`` después de alcanzarlo). Si no,
            # el punto crítico y el tirón incluirían todo el tiempo de pie
            # (cambios de postura, dejar la barra) y las reglas de bloqueo y
            # del tirón se calcularían sobre movimientos que no son la
            # repetición.
            self._state = CounterState.REST
            cut = (self._deep_t or self._last_t) + self.post_window_s
            lockout = [s for s in self._samples if s["t"] > (self._deep_t or cut)]
            self._samples = [s for s in self._samples if s["t"] <= cut]
            self._extreme, self._turn_t = self._early_extreme, self._early_turn_t
            end_t = self._samples[-1]["t"] if self._samples else self._last_t
            self._pending = self._close(end_t, None)
            self._pending.post_samples = [s for s in lockout if s["t"] <= cut] or self._samples[-1:]
        return self._finalize()

    def update(self, value: float | None, t: float, sample: dict | None = None) -> Repetition | None:
        """Procesa una muestra; devuelve la repetición si acaba de completarse."""
        if not self.enabled:
            return None
        if not self._armed:
            if value is None or self._away(value):
                self._arm_since = None
                return None
            if self._arm_since is None:
                self._arm_since = t
            if sample is not None:  # reposo inicial: sirve de ventana previa
                self._rest_buffer.append(sample)
                while self._rest_buffer and t - self._rest_buffer[0]["t"] > self.pre_window_s:
                    self._rest_buffer.pop(0)
            if t - self._arm_since >= self.arm_s:
                self._armed = True
            return None
        done: Repetition | None = None
        if self._state == CounterState.FINISHING:
            assert self._pending is not None
            leaving = value is not None and self._away(value)
            if not leaving and sample is not None and t - self._pending.end_t <= self.post_window_s:
                self._pending.post_samples.append(sample)
            if leaving or t - self._pending.end_t >= self.post_window_s:
                self._state = CounterState.REST
                done = self._finalize()
                # Las muestras de reposo finales sirven de reposo inicial de la siguiente.
                self._rest_buffer = list(done.post_samples) if done else []
            if not leaving:
                return done
        if value is None:
            return done
        self._last_t = t
        if self._state == CounterState.REST:
            if self._away(value):
                self._state, self._start_t, self._extreme = CounterState.MOVING, t, value
                self._turn_t = t
                self._deep_t = None
                self._samples = []
            elif sample is not None:
                self._rest_buffer.append(sample)
                while self._rest_buffer and t - self._rest_buffer[0]["t"] > self.pre_window_s:
                    self._rest_buffer.pop(0)
                return done
        if sample is not None:
            self._samples.append(sample)
        if self._more_extreme(value):
            self._extreme, self._turn_t = value, t
        if self._state == CounterState.TURNED and self._deep_t is not None                 and t - self._deep_t <= self.post_window_s and self._more_early(value):
            self._early_extreme, self._early_turn_t = value, t
        if self._state == CounterState.MOVING and self._deep(value):
            self._state = CounterState.TURNED
            self._deep_t, self._early_extreme, self._early_turn_t = t, self._extreme, self._turn_t
        elif self._state == CounterState.MOVING and self._back(value):
            self._state = CounterState.REST  # movimiento parcial: no cuenta
        elif (self.count_on_turn and self._state == CounterState.TURNED
              and self._counted_index is None and not self._back(value)
              and t - self._start_t >= self.min_duration_s):
            # En el bloqueo (o en cuanto se cumple la duración mínima, si el
            # tirón fue rápido): se cuenta ya; se entrega al volver al reposo.
            self.count += 1
            self._counted_index = self.count
        elif self._state == CounterState.TURNED and self._back(value):
            self._state = CounterState.REST
            if self._counted_index is not None or t - self._start_t >= self.min_duration_s:
                rep = self._close(t, sample)
                if self.post_window_s > 0:
                    self._pending, self._state = rep, CounterState.FINISHING
                else:
                    self._pending = rep
                    done = self._finalize()
                    self._rest_buffer = list(rep.post_samples)
        return done
