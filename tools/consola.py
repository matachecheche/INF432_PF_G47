# -*- coding: utf-8 -*-
"""Consola de Windows en UTF-8 · INF432 · Grupo 47.

PowerShell 5.1 usa por defecto la página de códigos 850/1252. Si Python escribe
UTF-8 (modo UTF-8 de Python 3.13+), los caracteres acentuados y el separador «·»
salen como «Â·» o «conexiÃ³n». No es un error del proyecto, pero asusta.

`utf8()` alinea las dos partes: pone la consola en 65001 y fuerza la salida de
Python a UTF-8. En Linux/macOS no hace nada.
"""
from __future__ import annotations

import os
import sys


def utf8() -> None:
    if os.name != "nt":
        return
    try:
        import ctypes
        ctypes.windll.kernel32.SetConsoleOutputCP(65001)       # type: ignore[attr-defined]
    except Exception:                                          # noqa: BLE001
        pass
    for flujo in (sys.stdout, sys.stderr):
        try:
            flujo.reconfigure(encoding="utf-8", errors="replace")
        except Exception:                                      # noqa: BLE001
            pass
