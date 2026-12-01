"""Optional Windows export workaround for restrictive temporary-directory ACLs.

Python 3.13's mode-0700 temporary directories can be inaccessible to a restricted
Windows process token. Inherit the user-owned export directory's ACL instead.
Only enabled by FOODWISE_WINDOWS_TEMP_COMPAT=1. Never changes model weights.
"""
import tempfile
import os
import uuid
from pathlib import Path
from keras.src.saving import saving_lib

def configure_export_temp():
    root = Path(__file__).resolve().parent / 'runs' / 'tmp'
    root.mkdir(parents=True, exist_ok=True)
    tempfile.tempdir = str(root)
    if os.environ.get('FOODWISE_WINDOWS_TEMP_COMPAT') != '1':
        return
    def inherited_temp(suffix=None, prefix=None, dir=None):
        parent = Path(dir or root)
        directory = parent / ((prefix or 'tmp') + uuid.uuid4().hex + (suffix or ''))
        directory.mkdir(mode=0o777)
        return str(directory)
    tempfile.mkdtemp = inherited_temp
    def make_temp_dir():
        directory = inherited_temp(dir=root)
        probe = Path(directory) / 'write_probe'
        probe.write_bytes(b'ok')
        probe.unlink()
        return directory
    saving_lib.get_temp_dir = make_temp_dir
