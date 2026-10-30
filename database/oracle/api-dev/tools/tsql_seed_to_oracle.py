#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""tsql_seed_to_oracle.py - Convierte database/sqlserver-legacy/03-seed-data.sql a Oracle.

Determinista (mismo input -> mismos bytes). Los tipos de cada columna se leen
de database/sqlserver-legacy/02-create-tables.sql.

Uso:
    python3 tools/tsql_seed_to_oracle.py          escribe database/oracle/api-dev/02-seed.sql
    python3 tools/tsql_seed_to_oracle.py --check  regenera en memoria y compara byte a byte
"""
import re
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
API_DEV = HERE.parent
REPO_ROOT = API_DEV.parents[2]
DDL_PATH = REPO_ROOT / "database" / "sqlserver-legacy" / "02-create-tables.sql"
SEED_PATH = REPO_ROOT / "database" / "sqlserver-legacy" / "03-seed-data.sql"
OUT_PATH = API_DEV / "02-seed.sql"


def strip_comments(sql):
    return re.sub(r"--[^\n]*", "", sql)


def parse_ddl(text):
    """Devuelve {tabla: [(columna, tipo_upper, es_identity), ...]} en orden."""
    text = strip_comments(text)
    tables = {}
    for m in re.finditer(r"CREATE TABLE (\w+) \((.*?)\n\);", text, re.S):
        cols = []
        for line in m.group(2).strip().split("\n"):
            line = line.strip().rstrip(",")
            cm = re.match(r"(\w+)\s+(NVARCHAR\(\w+\)|DECIMAL\(\d+,\d+\)|\w+)(.*)$", line)
            if cm:
                cols.append((cm.group(1), cm.group(2).upper(), "IDENTITY" in cm.group(3)))
        tables[m.group(1)] = cols
    return tables


def split_top(s, sep):
    """Separa s por sep respetando comillas simples y parentesis."""
    parts, buf, depth, inq, i = [], [], 0, False, 0
    while i < len(s):
        c = s[i]
        if inq:
            buf.append(c)
            if c == "'":
                if i + 1 < len(s) and s[i + 1] == "'":
                    buf.append("'")
                    i += 1
                else:
                    inq = False
        elif c == "'":
            inq = True
            buf.append(c)
        elif c == "(":
            depth += 1
            buf.append(c)
        elif c == ")":
            depth -= 1
            buf.append(c)
        elif c == sep and depth == 0:
            parts.append("".join(buf))
            buf = []
        else:
            buf.append(c)
        i += 1
    parts.append("".join(buf))
    return parts


def convert_value(val, coltype):
    v = val.strip()
    if v.upper() == "NULL":
        return "NULL"
    if v[:2] in ("N'", "n'"):
        v = v[1:]
    if not v.startswith("'"):
        return v
    body = v[1:-1]
    if coltype == "DATETIME2":
        m = re.fullmatch(r"(\d{4}-\d{2}-\d{2})[T ](\d{2}:\d{2}:\d{2})(\.\d+)?", body)
        if m:
            frac = m.group(3)
            if frac:
                return "TO_TIMESTAMP('%s %s%s', 'YYYY-MM-DD HH24:MI:SS.FF')" % (m.group(1), m.group(2), frac)
            return "TO_TIMESTAMP('%s %s', 'YYYY-MM-DD HH24:MI:SS')" % (m.group(1), m.group(2))
        raise ValueError("fecha DATETIME2 no reconocida: " + v)
    if coltype == "DATE":
        m = re.fullmatch(r"(\d{4}-\d{2}-\d{2})(?:[T ].*)?", body)
        if m:
            return "DATE '%s'" % m.group(1)
        raise ValueError("fecha DATE no reconocida: " + v)
    if coltype == "TIME":
        m = re.fullmatch(r"(\d{2}:\d{2})(?::\d{2}(?:\.\d+)?)?", body)
        if m:
            return "'%s'" % m.group(1)
        raise ValueError("hora TIME no reconocida: " + v)
    return v


SKIP = re.compile(r"^\s*(GO|USE\b.*|PRINT\b.*|SET\s+NOCOUNT\b.*|SET\s+IDENTITY_INSERT\b.*)\s*;?\s*$", re.I)
INSERT = re.compile(r"INSERT INTO (\w+)\s*\(([^)]*)\)\s*VALUES\s*(.*?);\s*$", re.S | re.I)


def convert(seed_text, tables):
    # Quita comentarios de linea y las sentencias ignoradas.
    lines = []
    for ln in seed_text.lstrip("﻿").split("\n"):
        if ln.lstrip().startswith("--") or SKIP.match(ln):
            continue
        lines.append(ln)
    body = "\n".join(lines)
    # Separa sentencias por ';' fuera de comillas/parentesis.
    stmts = [s.strip() for s in split_top(body, ";") if s.strip()]
    out = [
        "-- 02-seed.sql: GENERADO por tools/tsql_seed_to_oracle.py desde database/sqlserver-legacy/03-seed-data.sql",
        "-- No editar a mano. Regenerar con: python3 tools/tsql_seed_to_oracle.py",
        "SET DEFINE OFF",
        "",
    ]
    counts = {}
    for st in stmts:
        m = INSERT.match(st + ";")
        if not m:
            raise ValueError("sentencia no soportada: " + st[:80])
        tname = m.group(1)
        cols = [c.strip() for c in m.group(2).split(",")]
        types = {c: t for c, t, _ in tables[tname]}
        ident = [c for c, _, i in tables[tname] if i]
        idcol = ident[0] if ident else None
        rows = [r.strip() for r in split_top(m.group(3), ",") if r.strip()]
        for n, r in enumerate(rows, 1):
            assert r.startswith("(") and r.endswith(")"), r[:60]
            vals = split_top(r[1:-1], ",")
            if len(vals) != len(cols):
                raise ValueError("columnas/valores no coinciden en %s fila %d" % (tname, n))
            conv = [convert_value(v, types[c]) for c, v in zip(cols, vals)]
            ocols, ovals = cols, conv
            if idcol and idcol not in cols:
                ocols = [idcol] + cols
                ovals = [str(counts.get(tname, 0) + 1)] + conv
            counts[tname] = counts.get(tname, 0) + 1
            out.append("INSERT INTO %s (%s) VALUES (%s);" % (tname, ", ".join(ocols), ", ".join(ovals)))
        out.append("COMMIT;")
        if idcol:
            out.append("ALTER TABLE %s MODIFY %s GENERATED BY DEFAULT AS IDENTITY (START WITH LIMIT VALUE);" % (tname, idcol))
        out.append("")
    return "\n".join(out), counts


def build():
    tables = parse_ddl(DDL_PATH.read_text(encoding="utf-8-sig"))
    text, counts = convert(SEED_PATH.read_text(encoding="utf-8"), tables)
    return text, counts


def main():
    text, counts = build()
    data = text.encode("utf-8")
    if "--check" in sys.argv:
        current = OUT_PATH.read_bytes() if OUT_PATH.exists() else b""
        if current == data:
            print("OK: 02-seed.sql coincide con la salida del convertidor (%d tablas, %d filas)" % (len(counts), sum(counts.values())))
            return 0
        print("FAIL: 02-seed.sql difiere de la salida del convertidor")
        return 1
    OUT_PATH.write_bytes(data)
    print("Escrito %s (%d tablas, %d filas)" % (OUT_PATH, len(counts), sum(counts.values())))
    return 0


if __name__ == "__main__":
    sys.exit(main())
