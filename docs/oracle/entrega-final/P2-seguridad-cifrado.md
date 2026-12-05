# P2: Seguridad y cifrado

Responsable: _(nombre)_ · Se conecta como **ADMIN** (para otorgar) y **CITARI** (para crear objetos) · Branch: `feature/final-seguridad-cifrado`

Enunciado: *2. Seguridad* (medidas como encriptación para datos sensibles) y, en el informe, *resultados de pruebas de seguridad*.

## Qué entregas

- `database/oracle/03-seguridad/031-cifrado.sql`: paquete o funciones de cifrado y el cambio en las columnas elegidas.
- `database/oracle/03-seguridad/032-pruebas-seguridad.sql`: las pruebas, con su resultado esperado.
- `docs/oracle/evidencias/final/p2-seguridad.md` y `docs/oracle/informe-final/p2-seguridad.md`.

## Paso 1: qué ya protege Autonomous Database

Antes de cifrar nada, documenta qué viene hecho. Autonomous Database cifra los datos en reposo por defecto (TDE) y cifra el tráfico con TLS al conectar con el wallet. Compruébalo en lugar de afirmarlo de memoria:

```sql
SELECT tablespace_name, encrypted FROM dba_tablespaces;
```

Esto es lo que cubre el cifrado "de disco". **No protege** de un usuario con SELECT sobre la tabla: lo ve en claro. Por eso el enunciado pide proteger datos sensibles de forma adicional, a nivel de columna.

## Paso 2: decidir qué es sensible

Revisa las tablas y escribe una lista corta con la razón de cada una. Candidatos:

| Columna | Tabla | Qué hacer |
|---|---|---|
| `contrasena_encriptada` | `superadmins`, `duenos_de_dominios` | No se cifra: se guarda un **hash con sal**. Revisa qué guarda hoy la API (si ya es bcrypt, solo documéntalo) |
| `correo` | `*_correos` | Cifrado reversible o enmascarado para el auditor |
| `telefono` | `*_telefonos` | Igual que correo |
| `notas` | `clientes` | Pueden contener datos personales |

Decide con criterio y explica por qué incluyes o dejas fuera cada una. Cifrar todo sin pensar rompe las búsquedas por correo (el inicio de sesión del dueño usa `ix_duenos_correos_correo`).

## Paso 3: implementar

Opciones, de la más simple a la más completa. Elige una y justifícala:

1. **`DBMS_CRYPTO`** (AES-256) con funciones `cifrar` y `descifrar` en un paquete. Necesita `GRANT EXECUTE ON DBMS_CRYPTO TO citari;` como ADMIN.
2. **Enmascarado para ciertos roles** con Data Redaction (`DBMS_REDACT`), por ejemplo para que `ROL_AUDITOR` vea el correo parcial. Confirma que está disponible en tu instancia.

Cuida la **llave**: si la guardas en la misma tabla que los datos, el cifrado no sirve. Guárdala fuera (por ejemplo en un esquema con acceso restringido) y explica el límite de esa decisión en el informe.

Si cambias el tipo de una columna (cifrado ocupa más espacio y puede necesitar `RAW` o `VARCHAR2` más largo), revisa que los índices, las vistas y la API siguen funcionando. Haz la prueba con una **copia** de la tabla antes de tocar la real.

## Paso 4: pruebas de seguridad

Las pruebas son parte de la nota. Hazlas en una tabla de tres columnas (prueba, resultado esperado, resultado obtenido) y guarda captura de cada una:

| Prueba | Debe pasar |
|---|---|
| Un SELECT directo sobre la columna cifrada devuelve algo ilegible | Sí |
| Descifrar con la función correcta devuelve el dato original | Sí |
| `USR_AUDITOR` no logra descifrar ni leer en claro | Sí |
| Tres contraseñas incorrectas bloquean la cuenta (ya probado en el Avance 1, cítalo) | Sí |
| Una contraseña débil es rechazada por `ORA12C_STRONG_VERIFY_FUNCTION` | Sí |
| Un usuario sin permiso recibe ORA-01031 (depende de los grants de P1) | Sí |
| Intento de inyección SQL en un parámetro de una función o procedimiento existente | La entrada no se ejecuta como SQL |

## Verificación final

- [ ] Tienes la lista de columnas sensibles con su razón.
- [ ] Un dato cifrado se ve ilegible y se recupera con la función.
- [ ] Todas las pruebas tienen captura y resultado.
- [ ] Los scripts se pueden ejecutar de nuevo.

## Texto para el informe (1 a 2 páginas)

Qué protege Autonomous Database por defecto, qué agregaste tú y por qué, el límite de tu solución (dónde está la llave) y la tabla de pruebas.

## Errores comunes

- **PLS-00201** al llamar `DBMS_CRYPTO`: falta el `GRANT EXECUTE`.
- Guardar la llave junto con los datos.
- Cifrar una columna con `UNIQUE` o índice: la búsqueda exacta deja de funcionar si el cifrado no es determinista.
