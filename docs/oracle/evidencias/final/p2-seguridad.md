# Evidencias P2: seguridad y cifrado

## Resumen de pruebas (prueba, esperado, obtenido)

| N.o | Prueba | Esperado | Obtenido | Script |
|---|---|---|---|---|
| 1 | SELECT directo sobre `documento_identidad_cifrado` | Bytes ilegibles | RAW hexadecimal; al convertirlo a texto, caracteres basura | 032b |
| 2 | Descifrar con `PKG_CIFRADO.DESCIFRAR` | Dato original | 50 de 50 filas coinciden con `ID-<cliente_id>`; ida y vuelta con tilde correcta; dos cifrados del mismo texto difieren (IV aleatorio) | 032b |
| 3 | `USR_AUDITOR` no lee ni descifra | Sin claro | Correo `xxxx@email.com` y telefono `****3001` (redaccion); tabla cifrada, vista y llave: ORA-00942; paquete: ORA-00904 | 032c |
| 4 | Tres contrasenas incorrectas bloquean la cuenta | Bloqueo | Citado del Avance 1; los perfiles vigentes tienen `FAILED_LOGIN_ATTEMPTS = 3` | 032a |
| 5 | Contrasena debil rechazada | ORA-28003 | `"debil"`: ORA-28219 (perfil obligatorio de ADB, antes que el nuestro). `"Abcdefghij12"`: ORA-28003 de `ORA12C_STRONG_VERIFY_FUNCTION`. La contrasena real no cambio (USR_AUDITOR sigue OPEN y conecto despues) | 032a |
| 6 | Usuario sin permiso | ORA-01031 | `CREATE TABLE` y `CREATE USER`: ORA-01031. `UPDATE/DELETE/INSERT` sin privilegio de objeto: ORA-41900 (mensaje de 23ai/26ai para el mismo caso) | 032c |
| 7 | Inyeccion SQL en parametro | Se trata como dato | `sp_crear_cliente` con `x' OR '1'='1' --` y `Robert'); DROP TABLE clientes;--`: se guardan literales, clientes 50 a 51, tras ROLLBACK 50. `fn_dominio_activo('1 OR 1=1; DROP ...')`: ORA-01722 | 032b |

Verificacion de la API tras los cambios: `GET /ready` devuelve `{"status":"ok"}` y `/api/v1/public/salon-linda/services` devuelve 200.

Fecha de ejecucion: 2026-12-07 / 2026-12-08 (UTC), Autonomous Database citarioracle (servicio citarioracle_tp). Salidas reales de make adb-sql, sin editar (solo se quitaron codigos de color y la linea de docker).

## 031-cifrado.sql (ADMIN), segunda ejecucion

```
[adb] 03-seguridad/031-cifrado.sql como ADMIN
PL/SQL procedure successfully completed.
PL/SQL procedure successfully completed.
PL/SQL procedure successfully completed.
Package CITARI_SEC.PKG_CIFRADO compiled
Package Body CITARI_SEC.PKG_CIFRADO compiled
Grant succeeded.
OBJECT_NAME    OBJECT_TYPE     STATUS    
______________ _______________ _________ 
PK_LLAVES      INDEX           VALID     
PKG_CIFRADO    PACKAGE         VALID     
PKG_CIFRADO    PACKAGE BODY    VALID     
LLAVES         TABLE           VALID     
USERNAME      ACCOUNT_STATUS    AUTHENTICATION_TYPE    
_____________ _________________ ______________________ 
CITARI_SEC    OPEN              NONE                   
   LLAVES_REGISTRADAS    BYTES_DE_LLAVE 
_____________________ _________________ 
                    1                32 
```

## 031b-cifrado-citari.sql (CITARI), segunda ejecucion

```
[adb] 03-seguridad/031b-cifrado-citari.sql como CITARI
PL/SQL procedure successfully completed.
0 rows inserted.
Commit complete.
Function FN_DESCIFRAR_SENSIBLE compiled
View V_CLIENTES_SENSIBLES_DESCIFRADO created.
   FILAS_CIFRADAS 
_________________ 
               50 
```

## 031c-grants-roles.sql (ADMIN)

```
[adb] 03-seguridad/031c-grants-roles.sql como ADMIN
OK: grants otorgados a ROL_SUPERADMIN.
PL/SQL procedure successfully completed.
GRANTEE           TABLE_NAME                         PRIVILEGE    
_________________ __________________________________ ____________ 
CITARI            PKG_CIFRADO                        EXECUTE      
ROL_SUPERADMIN    PKG_CIFRADO                        EXECUTE      
ROL_SUPERADMIN    V_CLIENTES_SENSIBLES_DESCIFRADO    SELECT       
```

## 033-redaccion.sql (ADMIN)

```
[adb] 03-seguridad/033-redaccion.sql como ADMIN
PL/SQL procedure successfully completed.
OBJECT_NAME           COLUMN_NAME    FUNCTION_TYPE       
_____________________ ______________ ___________________ 
CLIENTES_CORREOS      CORREO         REGEXP REDACTION    
CLIENTES_TELEFONOS    TELEFONO       REGEXP REDACTION    
OBJECT_NAME           POLICY_NAME               ENABLE    EXPRESSION                                                 
_____________________ _________________________ _________ __________________________________________________________ 
CLIENTES_CORREOS      RED_CLIENTES_CORREOS      YES       SYS_CONTEXT('SYS_SESSION_ROLES','ROL_AUDITOR') = 'TRUE'    
CLIENTES_TELEFONOS    RED_CLIENTES_TELEFONOS    YES       SYS_CONTEXT('SYS_SESSION_ROLES','ROL_AUDITOR') = 'TRUE'    
```

## 032a-pruebas-seguridad-admin.sql (ADMIN)

```
[adb] 03-seguridad/032a-pruebas-seguridad-admin.sql como ADMIN
== Paso 1: cifrado en reposo de ADB (TDE)
TABLESPACE_NAME    ENCRYPTED    
__________________ ____________ 
DATA               YES          
DBFS_DATA          YES          
SAMPLESCHEMA       NO           
SYSAUX             YES          
SYSTEM             YES          
TEMP               YES          
UNDOTBS1           YES          
UNDO_8             YES          
8 rows selected. 
   TS# ENCRYPTIONALG    ENCRYPTEDTS    
______ ________________ ______________ 
     0 AES256           YES            
     1 AES256           YES            
     2 AES256           YES            
     4 AES256           YES            
     5 AES256           YES            
     6 AES256           YES            
     8 AES256           YES            
7 rows selected. 
== Paso 1: cifrado en transito (TLS) de esta sesion
PROTOCOLO    AUTENTICACION    
____________ ________________ 
tcps         PASSWORD         
== Paso 2: contrasenas de la app (solo prefijo y longitud, no el hash)
TABLA                 PREFIJO       LARGO    FILAS 
_____________________ __________ ________ ________ 
superadmins           $2b$             60       50 
duenos_de_dominios    $2b$             60       50 
== Esquema de la llave: sin login y sin acceso para los roles de P1
USERNAME      AUTHENTICATION_TYPE    
_____________ ______________________ 
CITARI_SEC    NONE                   
GRANTEE           TABLE_NAME     PRIVILEGE    
_________________ ______________ ____________ 
CITARI            PKG_CIFRADO    EXECUTE      
ROL_SUPERADMIN    PKG_CIFRADO    EXECUTE      
no rows selected
== Prueba 4 (cita del Avance 1): perfil con 3 intentos fallidos
PROFILE                  RESOURCE_NAME            LIMIT    
________________________ ________________________ ________ 
PERFIL_ADMINISTRATIVO    FAILED_LOGIN_ATTEMPTS    3        
PERFIL_ADMINISTRATIVO    PASSWORD_LOCK_TIME       1        
PERFIL_OPERATIVO         FAILED_LOGIN_ATTEMPTS    3        
PERFIL_OPERATIVO         PASSWORD_LOCK_TIME       1        
== Prueba 5a: contrasena corta. ADB aplica primero su perfil obligatorio (ORA-28219) y la contrasena real NO cambia
Error starting at line : 34 File @ /oracle/03-seguridad/032a-pruebas-seguridad-admin.sql
In command -
ALTER USER usr_auditor IDENTIFIED BY "debil"
Error report -
ORA-28219: password verification failed for mandatory profile
ORA-20000: password length less than 8 characters
== Prueba 5b: 12 caracteres con mayuscula, minuscula y digito, pero sin caracter especial. La rechaza la funcion del perfil (esperado ORA-28003)
Error starting at line : 36 File @ /oracle/03-seguridad/032a-pruebas-seguridad-admin.sql
In command -
ALTER USER usr_auditor IDENTIFIED BY "Abcdefghij12"
Error report -
ORA-28003: The password chosen did not meet the required complexity rules set by your organization.
ORA-20000: password must contain 2 or more uppercase characters
== Comprobacion: USR_AUDITOR sigue en el perfil y abierto
USERNAME       PROFILE                  ACCOUNT_STATUS    
______________ ________________________ _________________ 
USR_AUDITOR    PERFIL_ADMINISTRATIVO    OPEN              
```

## 032b-pruebas-seguridad-citari.sql (CITARI)

```
[adb] 03-seguridad/032b-pruebas-seguridad-citari.sql como CITARI
== Prueba 1: SELECT directo sobre la columna cifrada (ilegible)
   CLIENTE_ID DOCUMENTO_IDENTIDAD_CIFRADO                                         
_____________ ___________________________________________________________________ 
            1 48687BC66144C779DFE3C3E27F2A001786B7D332767184D084E7F1A2BC0D1547    
            2 9D9F83F67552D9763890F7AA59BECF3ACEAF99B5A1D4E4F33045C63613B963E3    
            3 27F0074C7F1BC318ECCE8CC59268A1DEC0610D47D8C3942028AEACC585425FBA    
   CLIENTE_ID COMO_TEXTO    
_____________ _____________ 
            1 ��vq���G      
            2 ί���6�c       
== Prueba 2: descifrar con la funcion correcta devuelve el original (ID-<cliente_id con 9 digitos>)
   CLIENTE_ID DOCUMENTO       
_____________ _______________ 
            1 ID-000000001    
            2 ID-000000002    
            3 ID-000000003    
   TOTAL    COINCIDEN 
________ ____________ 
      50           50 
== Ida y vuelta con tildes y IV aleatorio (dos cifrados del mismo texto difieren)
IDA_Y_VUELTA    IV             
_______________ ______________ 
Peña 123        IV distinto    
== La app ve correo y telefono en claro (redaccion no aplica a CITARI)
CORREO                     
__________________________ 
juan.vargas@email.com      
maria.cordero@email.com    
TELEFONO     
____________ 
8877-3001    
8877-3002    
== CITARI no puede leer la llave directamente
Error starting at line : 31 File @ /oracle/03-seguridad/032b-pruebas-seguridad-citari.sql
In command -
SELECT COUNT(*) FROM citari_sec.llaves
Error at Command Line : 31 Column : 33 File @ /oracle/03-seguridad/032b-pruebas-seguridad-citari.sql
Error report -
SQL Error: ORA-00942: table or view "CITARI_SEC"."LLAVES" does not exist
== Prueba 7a: texto malicioso en un parametro VARCHAR2 de sp_crear_cliente se guarda como dato
clientes antes=50 despues=51 (solo +1: no se ejecuto como SQL)
filas con el correo malicioso literal=1
apellido_1 guardado literal=Robert'); DROP TABLE clientes;--
tras ROLLBACK clientes=50
PL/SQL procedure successfully completed.
== Prueba 7b: texto malicioso donde se espera un NUMBER se rechaza por tipo (ORA-01722)
Error starting at line : 59 File @ /oracle/03-seguridad/032b-pruebas-seguridad-citari.sql
In command -
SELECT fn_dominio_activo('1 OR 1=1; DROP TABLE clientes') FROM dual
Error at Command Line : 59 Column : 26 File @ /oracle/03-seguridad/032b-pruebas-seguridad-citari.sql
Error report -
SQL Error: ORA-01722: unable to convert string value containing 'O' to a number: 
ORA-03302: (ORA-01722 details) invalid string value: 1 OR 1=1; DROP TABLE clientes
== La tabla clientes sigue intacta
   CLIENTES 
___________ 
         50 
```

## 032c-pruebas-seguridad-auditor.sql (USR_AUDITOR)

```
[adb] 03-seguridad/032c-pruebas-seguridad-auditor.sql como USR_AUDITOR
USUARIO        
______________ 
USR_AUDITOR    
== Prueba 3a: el auditor ve correo y telefono redactados (parcial)
CORREO            
_________________ 
xxxx@email.com    
xxxx@email.com    
xxxx@email.com    
TELEFONO    
___________ 
****3001    
****3002    
****3003    
== Prueba 3b: no puede leer el dato cifrado ni la vista descifrada ni la llave
Error starting at line : 15 File @ /oracle/03-seguridad/032c-pruebas-seguridad-auditor.sql
In command -
SELECT * FROM citari.clientes_datos_sensibles FETCH FIRST 1 ROWS ONLY
Error at Command Line : 15 Column : 22 File @ /oracle/03-seguridad/032c-pruebas-seguridad-auditor.sql
Error report -
SQL Error: ORA-00942: table or view "CITARI"."CLIENTES_DATOS_SENSIBLES" does not exist
Error starting at line : 16 File @ /oracle/03-seguridad/032c-pruebas-seguridad-auditor.sql
In command -
SELECT * FROM citari.v_clientes_sensibles_descifrado FETCH FIRST 1 ROWS ONLY
Error at Command Line : 16 Column : 22 File @ /oracle/03-seguridad/032c-pruebas-seguridad-auditor.sql
Error report -
SQL Error: ORA-00942: table or view "CITARI"."V_CLIENTES_SENSIBLES_DESCIFRADO" does not exist
Error starting at line : 17 File @ /oracle/03-seguridad/032c-pruebas-seguridad-auditor.sql
In command -
SELECT * FROM citari_sec.llaves
Error at Command Line : 17 Column : 26 File @ /oracle/03-seguridad/032c-pruebas-seguridad-auditor.sql
Error report -
SQL Error: ORA-00942: table or view "CITARI_SEC"."LLAVES" does not exist
== Prueba 3c: no puede ejecutar el paquete de descifrado
Error starting at line : 20 File @ /oracle/03-seguridad/032c-pruebas-seguridad-auditor.sql
In command -
SELECT citari_sec.pkg_cifrado.descifrar('00') FROM dual
Error at Command Line : 20 Column : 8 File @ /oracle/03-seguridad/032c-pruebas-seguridad-auditor.sql
Error report -
SQL Error: ORA-00904: "CITARI_SEC"."PKG_CIFRADO"."DESCIFRAR": invalid identifier
== Prueba 6a: privilegio de sistema que no tiene (esperado ORA-01031)
Error starting at line : 23 File @ /oracle/03-seguridad/032c-pruebas-seguridad-auditor.sql
In command -
CREATE TABLE prueba_sin_permiso (a NUMBER)
Error report -
ORA-01031: insufficient privileges
Error starting at line : 24 File @ /oracle/03-seguridad/032c-pruebas-seguridad-auditor.sql
In command -
CREATE USER usuario_no_autorizado NO AUTHENTICATION
Error report -
ORA-01031: insufficient privileges
== Prueba 6b: escribir sin permiso de objeto (en 23ai/26ai Oracle lo informa como ORA-41900, equivalente a ORA-01031)
Error starting at line : 26 File @ /oracle/03-seguridad/032c-pruebas-seguridad-auditor.sql
In command -
UPDATE citari.clientes SET nombre = 'x' WHERE cliente_id = 1
Error at Command Line : 26 Column : 15 File @ /oracle/03-seguridad/032c-pruebas-seguridad-auditor.sql
Error report -
SQL Error: ORA-41900: missing UPDATE privilege on "CITARI"."CLIENTES"
Error starting at line : 27 File @ /oracle/03-seguridad/032c-pruebas-seguridad-auditor.sql
In command -
DELETE FROM citari.clientes_correos WHERE cliente_id = 1
Error at Command Line : 27 Column : 20 File @ /oracle/03-seguridad/032c-pruebas-seguridad-auditor.sql
Error report -
SQL Error: ORA-41900: missing DELETE privilege on "CITARI"."CLIENTES_CORREOS"
Error starting at line : 28 File @ /oracle/03-seguridad/032c-pruebas-seguridad-auditor.sql
In command -
INSERT INTO citari.dominios (nombre) VALUES ('x')
Error at Command Line : 28 Column : 20 File @ /oracle/03-seguridad/032c-pruebas-seguridad-auditor.sql
Error report -
SQL Error: ORA-41900: missing INSERT privilege on "CITARI"."DOMINIOS"
Rollback complete.
```

## 032d-pruebas-seguridad-superadmin.sql (USR_SUPERADMIN)

```
[adb] 03-seguridad/032d-pruebas-seguridad-superadmin.sql como USR_SUPERADMIN
USUARIO           
_________________ 
USR_SUPERADMIN    
== Descifra por la vista (el SELECT de la vista basta)
   CLIENTE_ID DOCUMENTO_IDENTIDAD    
_____________ ______________________ 
            1 ID-000000001           
            2 ID-000000002           
            3 ID-000000003           
== Sin SELECT sobre la tabla cifrada (esperado ORA-00942: minimo privilegio)
Error starting at line : 12 File @ /oracle/03-seguridad/032d-pruebas-seguridad-superadmin.sql
In command -
SELECT citari_sec.pkg_cifrado.descifrar(documento_identidad_cifrado) AS documento FROM citari.clientes_datos_sensibles FETCH FIRST 1 ROWS ONLY
Error at Command Line : 12 Column : 95 File @ /oracle/03-seguridad/032d-pruebas-seguridad-superadmin.sql
Error report -
SQL Error: ORA-00942: table or view "CITARI"."CLIENTES_DATOS_SENSIBLES" does not exist
== Correo y telefono en claro para el superadmin
CORREO                     
__________________________ 
juan.vargas@email.com      
maria.cordero@email.com    
carlos.monge@email.com     
TELEFONO     
____________ 
8877-3001    
8877-3002    
8877-3003    
== Ni el superadmin lee la llave (esperado ORA-00942)
Error starting at line : 17 File @ /oracle/03-seguridad/032d-pruebas-seguridad-superadmin.sql
In command -
SELECT * FROM citari_sec.llaves
Error at Command Line : 17 Column : 26 File @ /oracle/03-seguridad/032d-pruebas-seguridad-superadmin.sql
Error report -
SQL Error: ORA-00942: table or view "CITARI_SEC"."LLAVES" does not exist
```


## Nota de verificación: `CITARI_SEC` aparece como OPEN

Verificado por el orquestador (2026-12-08):

```
USERNAME      ACCOUNT_STATUS    AUTHENTICATION_TYPE
CITARI_SEC    OPEN              NONE
```

`AUTHENTICATION_TYPE = NONE` significa que `CITARI_SEC` es una cuenta solo de esquema (`NO AUTHENTICATION`): no tiene contraseña y **nadie puede iniciar sesión con ella**. Oracle muestra estas cuentas como `OPEN` porque el estado se refiere al bloqueo, no a la posibilidad de autenticarse. Los objetos del esquema (la llave y `PKG_CIFRADO`) solo se usan a través de los privilegios concedidos.
