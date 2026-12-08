# Seguridad y cifrado de datos sensibles

## Qué protege Autonomous Database por defecto

Antes de agregar controles propios se verificó, mediante consultas, lo que la instancia ya ofrece. Todos los tablespaces con datos de la aplicación (`DATA`, `SYSTEM`, `SYSAUX`, `UNDOTBS1`, `TEMP`) aparecen con `ENCRYPTED = YES`, y `V$ENCRYPTED_TABLESPACES` reporta el algoritmo AES256; la única excepción es `SAMPLESCHEMA`, que no contiene datos de Citari. El tráfico viaja cifrado porque la sesión usa el protocolo `tcps` con el wallet, y el banner de red muestra los servicios de cifrado y suma de verificación activos (Oracle, s. f.-a). Las contraseñas de la aplicación ya se almacenan como hash bcrypt con sal: las 50 filas de `superadmins` y las 50 de `duenos_de_dominios` empiezan con el prefijo `$2b$` y miden 60 caracteres, por lo que no requieren cifrado reversible.

Este cifrado de disco y de red no protege frente a un usuario con permiso de lectura: cualquier cuenta con SELECT sobre una tabla ve los datos en claro, porque la base los descifra de forma transparente. De ahí la necesidad de una capa adicional a nivel de columna.

## Qué se agregó y por qué

La API lee correos, teléfonos y notas en claro con el usuario `CITARI`, y el inicio de sesión del dueño busca por correo. Cifrar esas columnas con un esquema no determinista habría roto ambas funciones, y con uno determinista habría filtrado igualdades. Por ello no se modificó ninguna columna existente; se aplicó el cifrado a un dato sensible nuevo, el documento de identidad del cliente, y se protegió la visualización de correo y teléfono con enmascaramiento por rol. Esta decisión se resume en la Tabla 1.

**Tabla 1. Decisión por dato sensible**

| Dato | Decisión | Razón |
|---|---|---|
| `contrasena_encriptada` | Sin cambio (bcrypt) | Un hash con sal no debe ser reversible |
| `correo`, `telefono` de clientes | Data Redaction para `ROL_AUDITOR` | La app y el login los necesitan en claro e indexados |
| `notas` de clientes | Sin cambio | Texto libre usado por la app; el auditor accede solo bajo política de lectura |
| Documento de identidad (nuevo) | Cifrado AES-256 en `CLIENTES_DATOS_SENSIBLES` | Dato nuevo, no lo lee ninguna ruta de la API |

El cifrado reversible usa `DBMS_CRYPTO` con AES-256, modo CBC y relleno PKCS5 (Oracle, s. f.-c). Cada valor lleva antepuesto un vector de inicialización aleatorio de 16 bytes, de modo que dos cifrados del mismo texto difieren (verificado en la prueba 2). Las funciones `cifrar` y `descifrar` están en el paquete `CITARI_SEC.PKG_CIFRADO`, definido con `AUTHID DEFINER`. La tabla `CLIENTES_DATOS_SENSIBLES` contiene un documento ficticio cifrado para cada uno de los 50 clientes, y la vista `V_CLIENTES_SENSIBLES_DESCIFRADO` lo devuelve en claro; solo `ROL_SUPERADMIN` tiene SELECT sobre la vista. La vista llama a un envoltorio propio de `CITARI` (`FN_DESCIFRAR_SENSIBLE`) porque en esta versión de la base, una vista que invoca directamente un paquete de otro esquema exige que el usuario final tenga privilegio sobre ese paquete (ORA-41900); con el envoltorio basta el SELECT sobre la vista.

Para correo y teléfono se usó Data Redaction (`DBMS_REDACT`), disponible en esta instancia (Oracle, s. f.-b). La política se activa cuando `SYS_CONTEXT('SYS_SESSION_ROLES','ROL_AUDITOR') = 'TRUE'`: el auditor ve `xxxx@email.com` y `****3001`, mientras que `CITARI` y `ROL_SUPERADMIN` ven el valor completo. La redacción se aplica al resultado de la consulta, no a los datos almacenados, por lo que índices y búsquedas no cambian.

## Dónde está la llave y su límite

La llave de 256 bits se genera con `DBMS_CRYPTO.RANDOMBYTES` dentro de la base y nunca aparece en un script. Se guarda en `CITARI_SEC.LLAVES`, un esquema creado con `NO AUTHENTICATION`, es decir, sin contraseña ni posibilidad de iniciar sesión. Separarla de los datos evita el error de guardar la llave junto al dato cifrado. Ningún rol de la aplicación tiene SELECT sobre esa tabla (las pruebas 3 y la prueba complementaria con el superadmin dan ORA-00942), y `ROL_AUDITOR` nunca recibe EXECUTE sobre el paquete. El límite es que `ADMIN`, y cualquier cuenta con privilegios de administración de la base, puede leer la tabla de llaves o ejecutar el paquete, y que el propio `CITARI` puede descifrar porque la aplicación lo requeriría. La solución protege frente a auditores, copias de la tabla y lectura casual, no frente a un administrador de la base. Una mejora posible, fuera del alcance, es custodiar la llave en un servicio externo de gestión de llaves (OCI Vault).

## Resultados de las pruebas

**Tabla 2. Pruebas de seguridad (detalle y salidas en `docs/oracle/evidencias/final/p2-seguridad.md`)**

| Prueba | Esperado | Obtenido |
|---|---|---|
| 1. SELECT directo sobre la columna cifrada | Ilegible | RAW hexadecimal; como texto, bytes basura |
| 2. Descifrar con la función | Dato original | 50 de 50 coinciden; IV distinto en cada cifrado |
| 3. `USR_AUDITOR` no descifra ni lee en claro | Sin acceso al claro | Correo y teléfono redactados; tabla cifrada, vista y llave ORA-00942; paquete ORA-00904 |
| 4. Tres contraseñas incorrectas bloquean la cuenta | Bloqueo | Probado en el Avance 1; perfiles con `FAILED_LOGIN_ATTEMPTS = 3` |
| 5. Contraseña débil | Rechazo | `"debil"`: ORA-28219 (perfil obligatorio de ADB); `"Abcdefghij12"`: ORA-28003 de `ORA12C_STRONG_VERIFY_FUNCTION`; la contraseña real no cambió |
| 6. Usuario sin permiso | ORA-01031 | ORA-01031 en `CREATE TABLE`/`CREATE USER`; ORA-41900 en escritura sin privilegio de objeto (mensaje equivalente de 23ai) |
| 7. Inyección SQL | Se trata como dato | Parámetros con `' OR '1'='1' --` y `'); DROP TABLE ...` se guardan literales; en un parámetro numérico, ORA-01722 |

Dos resultados difieren de lo anticipado y se informan tal como ocurrieron. En la prueba 5, ADB aplica primero su perfil obligatorio, por lo que una contraseña muy corta falla con ORA-28219 antes de llegar a la función del perfil; para demostrar ORA-28003 se usó una contraseña de 12 caracteres sin complejidad suficiente. En la prueba 6, la versión de la base reporta ORA-41900 en lugar de ORA-01031 cuando falta un privilegio de objeto, y el ORA-01031 clásico aparece con privilegios de sistema. En la prueba 7 los procedimientos usan variables de enlace de PL/SQL, de modo que la entrada nunca se concatena como SQL.

## Referencias

Oracle. (s. f.-a). *Autonomous Database Serverless: Security* [Documentación]. Oracle Help Center. https://docs.oracle.com/en/cloud/paas/autonomous-database/serverless/adbsb/

Oracle. (s. f.-b). *Oracle Database Security Guide: Using Oracle Data Redaction*. Oracle Help Center. https://docs.oracle.com/en/database/oracle/oracle-database/

Oracle. (s. f.-c). *Oracle Database PL/SQL Packages and Types Reference: DBMS_CRYPTO*. Oracle Help Center. https://docs.oracle.com/en/database/oracle/oracle-database/
