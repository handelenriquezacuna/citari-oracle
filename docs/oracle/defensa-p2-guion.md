# Guion de defensa P2: seguridad y cifrado (3 a 5 minutos)

Script que acompaña este guion: `database/oracle/defensa/P2-HISTORIA.sql` (partes A, B y C, una por conexión). Antes, aplicar `database/oracle/03-seguridad/P2-COMPLETO.sql` como ADMIN.

Base: PROYECTOUFI. Herramienta: SQL Developer con el wallet del grupo. Ten abiertas tres conexiones: ADMIN, USR_AUDITOR y USR_SUPERADMIN.
`PERFIL_ADMINISTRATIVO` permite 1 sesión por usuario: nadie más debe estar conectado con esos usuarios durante la demo.

## 1. Qué ya protege la base (40 s, conexión ADMIN)

> "Antes de agregar algo, verificamos lo que Autonomous Database ya hace. Los tablespaces están cifrados con AES-256 (TDE), la conexión viaja por TCPS con el wallet y las contraseñas de la aplicación son hashes bcrypt, no texto."

```sql
SELECT tablespace_name, encrypted FROM dba_tablespaces;
SELECT SYS_CONTEXT('USERENV','NETWORK_PROTOCOL') FROM dual;          -- tcps
SELECT SUBSTR(contrasena_encriptada,1,4), LENGTH(contrasena_encriptada) FROM citari.superadmins FETCH FIRST 1 ROWS ONLY;
```

> "Pero eso no protege de un usuario que tiene SELECT: la base le descifra todo de forma transparente. Por eso agregamos dos capas propias."

## 2. Cifrado de columna (90 s, conexión ADMIN)

> "Ciframos un dato sensible nuevo, el documento de identidad del cliente, con DBMS_CRYPTO: AES-256, modo CBC y un IV aleatorio por valor. No ciframos el correo ni el teléfono porque la API los busca y el login usa el correo; con cifrado no determinista esas búsquedas dejarían de funcionar."

```sql
SELECT cliente_id, documento_identidad_cifrado FROM citari.clientes_datos_sensibles FETCH FIRST 3 ROWS ONLY;   -- RAW ilegible
SELECT citari_sec.pkg_cifrado.cifrar('x') a, citari_sec.pkg_cifrado.cifrar('x') b FROM dual;                    -- distintos: IV aleatorio
SELECT username, authentication_type FROM dba_users WHERE username = 'CITARI_SEC';                               -- NONE
```

> "La llave se generó dentro de la base con RANDOMBYTES y nunca aparece en un script. Vive en el esquema CITARI_SEC, que no tiene contraseña ni puede iniciar sesión: separada de los datos."

## 3. Quién puede ver qué (90 s, conexiones USR_AUDITOR y USR_SUPERADMIN)

Como **USR_AUDITOR**:

```sql
SELECT correo FROM citari.clientes_correos FETCH FIRST 3 ROWS ONLY;          -- xxxx@email.com  (Data Redaction)
SELECT telefono FROM citari.clientes_telefonos FETCH FIRST 3 ROWS ONLY;      -- ****3001
SELECT * FROM citari.v_clientes_sensibles_descifrado;                         -- ORA-00942
SELECT citari_sec.pkg_cifrado.descifrar('00') FROM dual;                      -- ORA-00904: ni siquiera ve que existe
UPDATE citari.clientes SET nombre = 'x' WHERE cliente_id = 1;                 -- ORA-01031
```

Como **USR_SUPERADMIN**:

```sql
SELECT cliente_id, documento_identidad FROM citari.v_clientes_sensibles_descifrado FETCH FIRST 3 ROWS ONLY;  -- en claro
SELECT correo FROM citari.clientes_correos FETCH FIRST 3 ROWS ONLY;                                         -- en claro
```

> "El enmascarado se aplica al resultado de la consulta, no a los datos guardados, así que los índices y la búsqueda por correo siguen funcionando."

## 4. Contraseñas e inyección SQL (40 s)

> "El perfil rechaza contraseñas débiles: ORA-28219 por el perfil obligatorio de ADB y ORA-28003 por nuestra función de verificación. Y frente a la inyección: la misma cadena `x' OR '1'='1` concatenada devuelve todas las filas, y como variable de enlace devuelve cero. Por eso todo el acceso usa variables de enlace."

(Mostrar la salida guardada de 032a y 032b en `docs/oracle/evidencias/final/p2-seguridad-proyectoufi.md`.)

## 5. Límite honesto (20 s)

> "ADMIN puede leer la llave: esto protege frente a auditores, copias de la tabla y lectura casual, no frente al administrador de la base. El siguiente paso sería custodiar la llave en OCI Vault."

## Preguntas probables

- **¿Por qué no cifraron el correo?** Lo usa el login y tiene índice; con IV aleatorio no se puede buscar, y con cifrado determinista se filtran las igualdades. Para el correo usamos Data Redaction.
- **¿Por qué el auditor recibe ORA-00904 y no ORA-01031?** Sin EXECUTE, Oracle no resuelve el nombre, así que no revela que la función existe.
- **¿Qué pasa con un respaldo de la tabla?** El Data Pump copia el RAW cifrado; sin la llave de CITARI_SEC no sirve.
