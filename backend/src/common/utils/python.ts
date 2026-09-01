/**
 * Resolves the Python interpreter used for the ML/optimization scripts.
 *
 * `PYTHON_BIN` lets a deployment pin an exact interpreter (e.g. a virtualenv
 * that has prophet/xgboost/ortools installed). Without it, fall back to the
 * platform default: `python` on Windows dev boxes, `python3` in the container.
 */
export function pythonCommand(): string {
  const override = process.env.PYTHON_BIN?.trim();
  if (override) {
    return override;
  }
  return process.platform === 'win32' ? 'python' : 'python3';
}
