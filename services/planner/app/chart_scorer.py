"""The chart model's scores for the chart reader's detections, in this
process: the promoted model (wingtip.chartmodel, promoted by
wingtip.model_registry into data/models/chart/current) loaded with the
scikit-learn it was pickled with, and read again whenever a promotion
rewrites it.

It was a container of its own, model-service, for this one call. It
moved here (2026-11-06) because the planner was its only caller and
already had the model's directory mounted: one fewer image to build,
push and keep healthy, and no HTTP hop on every plan. scikit-learn and
joblib are imported on first use, so a planner that never scores pays
nothing for them at start.

`score_detections` is the seam: app.chart_model calls it, and a test
replaces it."""

import json
from pathlib import Path

from wingtip import model_registry, reread

# Where the promoted chart model is. A module attribute, not read once
# into the functions, so a test points it at a temporary directory.
CHART_MODEL_DIR: Path = model_registry.CHART_CURRENT_DIR


def _chart_files() -> list:
    return [CHART_MODEL_DIR / "model.joblib", CHART_MODEL_DIR / "metrics.json"]


# Kept while the files are unchanged, read again the moment either
# changes (wingtip.reread): a promotion (wingtip.model_registry.promote)
# renames new files over these under a running planner, and a stat each
# per call is what makes the next score come from the new ones, with no
# restart. One caller unpickles while the others wait for it.
@reread.when_changed(maxsize=1)
def _read_chart_model(model: Path, metrics: Path) -> dict:
    import joblib

    return {"model": joblib.load(model), "metrics": json.loads(metrics.read_text())}


def _chart_model() -> dict | None:
    """The promoted chart model, or None while there is none."""
    return _read_chart_model(*_chart_files())


def score_detections(rows: list[dict]) -> list | None:
    """The chart model's score for each of the chart reader's detections,
    from their feature rows (wingtip.chartfeatures), in order; None where
    no chart model is promoted, or it will not load or score. Never an
    error: the planner ranks by the palette's constants then, as it did
    before there was a model.

    The rows are reindexed to the columns the model was fitted on, so a
    retrain that adds or drops a feature changes what is scored with no
    change here, and a feature not sent reads as 0. Each score is held to
    the scale the model was trained on (metrics.json's rating_range): a
    linear model extrapolates past it."""
    try:
        state = _chart_model()
        if state is None:
            return None
        if not rows:
            return []
        import pandas as pd

        metrics = state["metrics"]
        X = pd.DataFrame(rows).reindex(columns=metrics["feature_cols"]).fillna(0.0)
        low, high = metrics.get("rating_range", (float("-inf"), float("inf")))
        return [round(min(max(float(s), low), high), 4) for s in state["model"].predict(X)]
    except Exception:  # noqa: BLE001 -- a broken model file is no scores, not a failed plan
        return None
