"""Motor de reglas técnicas (común a los tres ejercicios).

Cada regla se declara en ``exercises/<id>/config.yaml``: característica,
comparador, umbral, tipo de criterio y fuente. Este módulo solo compara; no
calcula variables ni decide cuándo empieza o termina una repetición.

Tipos de criterio (``kind``):

* ``reglamentario``: deriva de la normativa deportiva oficial (IPF).
* ``biomecanico``: parámetro complementario sustentado en literatura
  biomecánica; no equivale a una falta reglamentaria.

Un umbral ``null`` significa "pendiente de definir": la regla devuelve
``no_configurado`` en lugar de inventar un criterio.

Madurez del umbral (``threshold_status``): ``pendiente`` (null), ``borrador``
(valor provisional documentado, sin validar) o ``validado``. Un umbral con
valor y sin estado declarado se trata como ``borrador``: nunca se presume
validado. El cliente debe mostrar los veredictos en borrador como tales.
"""
from __future__ import annotations

import operator
from collections.abc import Iterable, Mapping
from dataclasses import dataclass
from enum import Enum
from typing import Any

COMPARATORS = {">=": operator.ge, "<=": operator.le, ">": operator.gt, "<": operator.lt}


class RuleStatus(str, Enum):
    PASS = "cumple"
    FAIL = "no_cumple"
    NOT_EVALUABLE = "no_evaluable"
    NOT_CONFIGURED = "no_configurado"


THRESHOLD_STATUSES = ("pendiente", "borrador", "validado")


class RuleKind(str, Enum):
    REGULATORY = "reglamentario"
    BIOMECHANICAL = "biomecanico"


@dataclass
class RuleResult:
    rule_id: str
    description: str
    kind: RuleKind
    status: RuleStatus
    value: float | None
    threshold: float | None
    source: str
    message: str
    # Característica evaluada y comparador de la regla: permiten que el cliente
    # dibuje el valor frente al umbral sin duplicar la configuración.
    feature: str = ""
    comparator: str = ""
    threshold_status: str = "pendiente"
    draft_reference: float | None = None
    draft_reference_note: str = ""

    def to_dict(self) -> dict[str, Any]:
        return {
            "rule_id": self.rule_id,
            "description": self.description,
            "kind": self.kind.value,
            "status": self.status.value,
            "value": self.value,
            "threshold": self.threshold,
            "source": self.source,
            "message": self.message,
            "feature": self.feature,
            "comparator": self.comparator,
            "threshold_status": self.threshold_status,
            "draft_reference": self.draft_reference,
            "draft_reference_note": self.draft_reference_note,
        }


@dataclass
class RuleSpec:
    id: str
    description: str
    feature: str
    comparator: str
    threshold: float | None
    kind: RuleKind  # obligatorio: distingue criterio reglamentario de biomecánico
    source: str = ""
    feedback_fail: str = ""
    feedback_pass: str = ""
    threshold_status: str = ""
    # Valor de referencia calculado como borrador (docs/11) que NO se usa para
    # decidir: el cliente puede dibujarlo junto a la medida, sin veredicto.
    draft_reference: float | None = None
    draft_reference_note: str = ""

    def __post_init__(self) -> None:
        if self.comparator not in COMPARATORS:
            raise ValueError(f"Comparador inválido en la regla {self.id}: {self.comparator}")
        self.kind = RuleKind(self.kind)
        if self.threshold is None:
            if self.threshold_status not in ("", "pendiente"):
                raise ValueError(f"Regla {self.id}: umbral null con estado '{self.threshold_status}'")
            self.threshold_status = "pendiente"
        else:
            # "" o "pendiente" (p. ej. al copiar una regla y darle valor) → borrador.
            if self.threshold_status in ("", "pendiente"):
                self.threshold_status = "borrador"
            if self.threshold_status not in ("borrador", "validado"):
                raise ValueError(f"Regla {self.id}: threshold_status debe ser uno de {THRESHOLD_STATUSES}")

    def evaluate(self, features: Mapping[str, float | None]) -> RuleResult:
        value = features.get(self.feature)
        if self.threshold is None:
            return RuleResult(self.id, self.description, self.kind, RuleStatus.NOT_CONFIGURED, value,
                              None, self.source, "Criterio pendiente de definir y validar",
                              self.feature, self.comparator, self.threshold_status,
                              self.draft_reference, self.draft_reference_note)
        if value is None:
            return RuleResult(self.id, self.description, self.kind, RuleStatus.NOT_EVALUABLE, None,
                              self.threshold, self.source,
                              "No evaluable: puntos clave insuficientes o no visibles",
                              self.feature, self.comparator, self.threshold_status,
                              self.draft_reference, self.draft_reference_note)
        ok = COMPARATORS[self.comparator](value, self.threshold)
        return RuleResult(
            self.id, self.description, self.kind, RuleStatus.PASS if ok else RuleStatus.FAIL, value,
            self.threshold, self.source, self.feedback_pass if ok else self.feedback_fail,
            self.feature, self.comparator, self.threshold_status,
            self.draft_reference, self.draft_reference_note,
        )


class RuleEngine:
    """Evalúa un conjunto de reglas sobre las características de una repetición."""

    def __init__(self, rules: Iterable[RuleSpec]) -> None:
        self.rules = list(rules)

    def evaluate(self, features: Mapping[str, float | None]) -> list[RuleResult]:
        return [r.evaluate(features) for r in self.rules]
