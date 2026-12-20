"""Canonical FoodWise v2 training entry point.

Training/evaluation runs only when invoked as a script.
"""
if __name__ == '__main__':
    import runpy
    from pathlib import Path
    runpy.run_path(str(Path(__file__).with_name('retrain_model.py')), run_name='__main__')
