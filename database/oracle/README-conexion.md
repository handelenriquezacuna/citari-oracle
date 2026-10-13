# Conexión a Oracle Autonomous Database desde SQL Developer

Guía para conectarse a la base de datos Citari en Oracle Autonomous Database (OCI) mediante wallet y ejecutar los scripts de `database/oracle/`.

## Requisitos

- Oracle SQL Developer 23.x o superior.
- Wallet en formato `.zip`, descargado desde la consola de OCI: Autonomous Database > Database connection > Download wallet. Se solicita una contraseña para el wallet al descargarlo; debe guardarse en un lugar seguro.
- Contraseñas de los usuarios (ADMIN, CITARI y usuarios de rol), compartidas por el canal privado del grupo.

## Crear la conexión en SQL Developer

1. Abrir SQL Developer y seleccionar Connections > New Connection (icono del signo más verde).
2. En **Name**, indicar un nombre descriptivo (por ejemplo `citari_ADMIN`).
3. En **Username** y **Password**, ingresar las credenciales del usuario correspondiente.
4. En **Connection Type**, seleccionar **Cloud Wallet**.
5. En **Configuration File**, seleccionar el archivo `.zip` del wallet (sin descomprimirlo).
6. En **Service**, elegir `<nombre>_medium`.
7. Presionar **Test**; el estado debe mostrar `Success`. Luego **Save** y **Connect**.

Se usa `_medium` porque ofrece un equilibrio de concurrencia y recursos adecuado para el trabajo del curso; `_low` prioriza la concurrencia con menos recursos por sesión y `_high` otorga más recursos pero limita las sesiones simultáneas.

## Una conexión por usuario

| Conexión | Uso |
| --- | --- |
| `ADMIN` | Solo para los scripts de `00-admin` (perfiles, roles, usuarios, quotas, teardown). |
| `CITARI` | Scripts de `01-ddl` y `02-datos` (dueño de los datos). |
| Usuarios de rol (`CITARI_ADMIN`, `CITARI_APP`, `CITARI_REPORTES`, `CITARI_AUD`) | Pruebas de privilegios y de auditoría. |

Debe verificarse siempre, en la pestaña de la hoja de trabajo, con qué conexión se ejecuta cada script.

## Regla de seguridad

El wallet y las contraseñas NUNCA se suben al repositorio (el wallet está incluido en `.gitignore`). Las contraseñas se comparten únicamente por un canal privado del grupo.

## Orden de ejecución

1. `00-admin/099-teardown.sql` (conexión ADMIN; solo si se reinicia el entorno desde cero).
2. `00-admin/001` a `004` (conexión ADMIN).
3. `01-ddl/010`, `011`, `012`, `013` (conexión CITARI).
4. `02-datos/020` (conexión CITARI).
5. `99-full-script.sql`: alternativa que une todo en un solo archivo.

Cada script se ejecuta con **Run Script (F5)**. Al terminar, debe revisarse la pestaña **Script Output** en busca de errores `ORA-`.

## Problemas comunes

| Error | Causa probable | Solución |
| --- | --- | --- |
| ORA-01017 | Usuario o contraseña inválidos. | Verificar mayúsculas, el usuario de la conexión y la contraseña compartida. |
| ORA-28000 | Cuenta bloqueada por el perfil (intentos fallidos). | Desbloquear desde ADMIN con `ALTER USER <usuario> ACCOUNT UNLOCK;`. |
| ORA-12506 / ACL o wallet incorrecto | Wallet de otra instancia o dañado, o acceso de red restringido por la lista de control de acceso (ACL) de la base. | Descargar de nuevo el wallet, confirmar el servicio `_medium` y que la IP de origen esté permitida en la ACL de OCI. |
| ORA-01950 | El usuario no tiene quota en el tablespace DATA. | Desde ADMIN: `ALTER USER <usuario> QUOTA UNLIMITED ON DATA;` o ajustar el script de usuarios. |
