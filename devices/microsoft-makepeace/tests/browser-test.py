#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Exercise the exported WebKit filter gate without launching GTK on the host."""
import ast
import hashlib
from pathlib import Path
import sys
from unittest.mock import Mock, mock_open, patch

path = Path(sys.argv[1])
tree = ast.parse(path.read_bytes(), str(path))
engine, = [n for n in tree.body if isinstance(n, ast.ClassDef) and n.name == "Engine"]
method, = [n for n in engine.body if isinstance(n, ast.FunctionDef) and n.name == "check_webkit"]
code = compile(ast.Module(body=[method], type_ignores=[]), str(path), "exec")


def check(digest, expected):
    glib, stage, browser = Mock(), Mock(), Mock()
    library = mock_open()
    if digest is None:
        library.side_effect = FileNotFoundError
    scope = {"GLib": glib, "web_stage": stage, "open": library}
    exec(code, scope)
    with patch.object(hashlib, "file_digest", create=True) as file_digest:
        file_digest.return_value.hexdigest.return_value = digest
        scope["check_webkit"](browser)
        library.assert_called_once_with("/usr/lib/libwebkitgtk-6.0.so.4.19.7", "rb")
        if digest is not None:
            file_digest.assert_called_once_with(library.return_value, "sha256")
    stage.assert_called_once_with(expected)
    browser.compile_rules.assert_not_called()
    if expected == "library-matched":
        glib.idle_add.assert_called_once_with(browser.compile_rules)
    else:
        glib.idle_add.assert_not_called()


check("34cfd2866e9f8f7092b3f8ae5bba79512838108a29c62e62d9af1563cec61999", "library-matched")
check("51a1176629779029eeb56536f46a9fa8b7cd3ff742b269634986a862d86e7c64", "library-matched")
check("0" * 64, "library-unconfirmed")
check(None, "library-unavailable")
print("PASS: only the two verified WebKit digests schedule filter compilation")
