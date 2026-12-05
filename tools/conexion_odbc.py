r"""Elección del controlador ODBC y diagnóstico de conexión · INF432 · Grupo 47.

POR QUÉ EXISTE
--------------
Windows trae un controlador antiquísimo llamado simplemente «SQL Server»
(DBNETLIB). Si se elige ese, la conexión falla con:

    [Microsoft][ODBC SQL Server Driver][DBNETLIB]No existe el servidor SQL Server...
    [Microsoft][ODBC SQL Server Driver]Atributo de cadena de conexión no válido (0)

porque DBNETLIB no entiende `Encrypt` ni `TrustServerCertificate` y no resuelve
instancias con nombre por TCP. El error NO significa que SQL Server esté mal
instalado: significa que se usó el controlador equivocado.

Ordenar los nombres alfabéticamente y tomar el último (`sorted(drivers)[-1]`)
elige «SQL Server» porque 'S' > 'O'. Hay que usar una lista de preferencia
explícita, que es lo que hace este módulo.
"""
from __future__ import annotations

# De más nuevo a más viejo. El último es el legacy de Windows: solo se usa si no
# hay ningún otro, y en ese caso sin los atributos que no entiende.
PREFERENCIA = (
    "ODBC Driver 18 for SQL Server",
    "ODBC Driver 17 for SQL Server",
    "ODBC Driver 16 for SQL Server",
    "ODBC Driver 13 for SQL Server",
    "SQL Server Native Client 11.0",
    "SQL Server Native Client 10.0",
    "SQL Server",
)
LEGACY = "SQL Server"


def disponibles() -> list[str]:
    import pyodbc
    return list(pyodbc.drivers())


def es_legacy(driver: str) -> bool:
    return driver.strip().lower() == LEGACY.lower()


def elegir_driver(pedido: str | None = None, lista: list[str] | None = None) -> str:
    """Devuelve el mejor controlador instalado. `pedido` fuerza uno concreto."""
    lista = disponibles() if lista is None else lista
    if pedido:
        if pedido not in lista:
            raise SystemExit(
                f"El controlador pedido no está instalado: {pedido}\n"
                f"Instalados: {lista}\n"
                f"Instala «ODBC Driver 18 for SQL Server» (punto 1.5 del manual).")
        return pedido
    for d in PREFERENCIA:
        if d in lista:
            return d
    # Nombres con otra grafía o versión más nueva: cualquiera que empiece por ODBC Driver
    for d in lista:
        if d.lower().startswith("odbc driver") and "sql server" in d.lower():
            return d
    raise SystemExit(
        "No hay ningún controlador ODBC de SQL Server instalado.\n"
        "Instala «ODBC Driver 18 for SQL Server» (punto 1.5 del manual) y vuelve a abrir PowerShell.")


def cadena_conexion(servidor: str, base: str, usuario: str | None = None,
                    clave: str | None = None, driver: str | None = None,
                    lista: list[str] | None = None) -> tuple[str, str]:
    """Construye la cadena de conexión. Devuelve (cadena, driver_usado)."""
    d = elegir_driver(driver, lista)
    cs = f"DRIVER={{{d}}};SERVER={servidor};DATABASE={base};"
    if usuario:
        cs += f"UID={usuario};PWD={clave};"
    else:
        cs += "Trusted_Connection=yes;"
    if not es_legacy(d):
        # DBNETLIB rechaza estos dos atributos con «Atributo de cadena de conexión no válido»
        cs += "TrustServerCertificate=yes;Encrypt=no"
    return cs, d


def candidatos_servidor(servidor: str) -> list[str]:
    """Grafías equivalentes que conviene probar cuando falla el nombre de instancia."""
    base = servidor.strip()
    extras = [base, r".\SQLEXPRESS", r"localhost\SQLEXPRESS", "localhost", "127.0.0.1",
              r"(local)\SQLEXPRESS", "127.0.0.1,1433"]
    vistos: list[str] = []
    for x in extras:
        if x and x not in vistos:
            vistos.append(x)
    return vistos


def consejo_fallo(servidor: str, driver: str, error: object) -> str:
    """Texto de ayuda según el mensaje de error devuelto por ODBC."""
    txt = str(error)
    lineas = [
        "",
        f"[fallo] No se pudo conectar a «{servidor}» con «{driver}».",
        f"        {txt.splitlines()[0][:200] if txt else ''}",
        "",
        "Comprueba en este orden:",
        "  1) ¿Está arrancado el servicio? En PowerShell:",
        '         Get-Service | Where-Object {$_.Name -like "MSSQL*"} | Format-Table Name,Status',
        "     Si ves MSSQL$SQLEXPRESS en Stopped:",
        "         Start-Service MSSQL$SQLEXPRESS        # PowerShell como administrador",
        "  2) ¿Cómo se llama REALMENTE la instancia?",
        "         Get-ItemProperty 'HKLM:\\SOFTWARE\\Microsoft\\Microsoft SQL Server\\Instance Names\\SQL'",
        "     Si el nombre es SQLEXPRESS, el servidor es .\\SQLEXPRESS",
        "     Si el nombre es MSSQLSERVER (instancia PREDETERMINADA), el servidor es",
        "     localhost A SECAS: no lleva \\SQLEXPRESS. Este es el caso más común cuando",
        "     se instaló la edición Developer o Standard en lugar de Express.",
        "  3) Prueba todas las grafías de una vez:",
        "         python tools/02_cargar_dw.py --diagnostico",
        "  4) Si ninguna conecta, abre «SQL Server Configuration Manager»:",
        "     Protocolos de red de SQLEXPRESS -> TCP/IP = Habilitado, y reinicia el servicio.",
        "     En Servicios, pon «SQL Server Browser» en Automático y arráncalo.",
        "",
    ]
    if es_legacy(driver):
        lineas += [
            "  ATENCIÓN: se está usando el controlador antiguo «SQL Server» (DBNETLIB).",
            "  Instala «ODBC Driver 18 for SQL Server» (punto 1.5 del manual): ese driver",
            "  no entiende Encrypt/TrustServerCertificate ni resuelve instancias con nombre.",
            "",
        ]
    if "18456" in txt:
        lineas += ["  Error 18456 = el servidor SÍ responde pero rechazó el usuario.",
                   "  Usa autenticación de Windows (no pases --usuario) o revisa la clave.", ""]
    if "4060" in txt or "Cannot open database" in txt:
        lineas += ["  Error 4060 = el servidor responde pero la base no existe todavía.",
                   "  Para la primera carga agrega --base-maestra.", ""]
    if "Atributo de cadena" in txt or "Invalid connection string attribute" in txt:
        lineas += ["  Ese atributo lo rechaza el driver legacy: instala el ODBC Driver 18.", ""]
    return "\n".join(lineas)


def conectar(servidor: str, base: str, usuario: str | None = None, clave: str | None = None,
             driver: str | None = None, timeout: int = 15):
    """Conecta y, si el nombre de instancia no responde, reintenta sin el sufijo.

    Caso típico: el manual dice ``localhost\\SQLEXPRESS`` pero la máquina tiene la
    instancia PREDETERMINADA (servicio MSSQLSERVER), que se llama ``localhost``.
    El reintento se anuncia siempre por pantalla; nunca es silencioso.

    Devuelve (conexion, driver, servidor_que_funciono).
    """
    import pyodbc
    cs, d = cadena_conexion(servidor, base, usuario, clave, driver)
    try:
        return pyodbc.connect(cs, autocommit=True, timeout=timeout), d, servidor
    except Exception as e:                                       # noqa: BLE001
        if "\\" not in servidor:
            print(consejo_fallo(servidor, d, e))
            raise SystemExit(2) from None
        host = servidor.split("\\")[0] or "localhost"
        print(f"[aviso] «{servidor}» no respondió. Probando «{host}» (instancia predeterminada)...")
        cs2, d2 = cadena_conexion(host, base, usuario, clave, driver)
        try:
            con = pyodbc.connect(cs2, autocommit=True, timeout=timeout)
        except Exception:                                        # noqa: BLE001
            print(consejo_fallo(servidor, d, e))
            raise SystemExit(2) from None
        print(f"[aviso] Conectó «{host}». Tu SQL Server usa la instancia predeterminada "
              f"(servicio MSSQLSERVER).")
        print(f"        En los próximos comandos escribe:  --servidor \"{host}\"")
        return con, d2, host


def probar(servidor: str, base: str = "master", usuario: str | None = None,
           clave: str | None = None, driver: str | None = None,
           lista: list[str] | None = None) -> None:
    """Prueba varias grafías de servidor e informa cuál funciona (--diagnostico)."""
    import pyodbc
    d = elegir_driver(driver, lista)
    print(f"Controlador elegido: {d}")
    if es_legacy(d):
        print("[aviso] Solo está el driver legacy «SQL Server». Instala ODBC Driver 18.")
    print(f"Base de prueba: {base}\n")
    alguno = False
    for s in candidatos_servidor(servidor):
        cs, _ = cadena_conexion(s, base, usuario, clave, d)
        try:
            con = pyodbc.connect(cs, autocommit=True, timeout=5)
            ver = con.execute("SELECT @@VERSION").fetchone()[0].splitlines()[0]
            nombre = con.execute("SELECT @@SERVERNAME").fetchone()[0]
            con.close()
            print(f"  OK     {s:28s} {nombre} · {ver[:60]}")
            if not alguno:
                print(f"\n  --> Usa:  --servidor \"{s}\"")
            alguno = True
        except Exception as e:                                   # noqa: BLE001
            primera = str(e).splitlines()[0]
            print(f"  falla  {s:28s} {primera[:110]}")
    if not alguno:
        print(consejo_fallo(servidor, d, "ninguna grafía conectó"))
    return None
