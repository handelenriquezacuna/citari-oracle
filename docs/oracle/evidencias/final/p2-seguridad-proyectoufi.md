# Evidencias P2 en PROYECTOUFI: seguridad y cifrado

Base: Autonomous Database `PROYECTOUFI` (Oracle 19c, 19.33), servicio `proyectoufi_low`, conexión TLS con el wallet del grupo.
Fecha de ejecución: 2026-12-08 (UTC). Salidas reales de SQLcl (`sql -S -cloudconfig`), sin editar; solo se quitaron los códigos de color.
La evidencia anterior, tomada en la base de desarrollo `citarioracle` (23ai), está en `p2-seguridad.md`.

## Resumen de pruebas

| N.o | Prueba | Esperado | Obtenido en PROYECTOUFI | Script |
|---|---|---|---|---|
| — | Cifrado en reposo (TDE) y en tránsito | Activo | 7 tablespaces con AES256 (solo `SAMPLESCHEMA` sin cifrar, no tiene datos de Citari); sesión `tcps` | 032a |
| — | Contraseñas de la app | Hash, no reversible | 50 + 50 filas con prefijo `$2b$` y 60 caracteres (bcrypt) | 032a |
| — | Aislamiento de la llave | Solo CITARI y ROL_SUPERADMIN ejecutan el paquete; nadie lee la tabla | `CITARI_SEC` con autenticación `NONE`; `ROL_AUDITOR` sin ningún privilegio sobre los objetos de cifrado | 032a |
| 1 | SELECT directo sobre la columna cifrada | Ilegible | RAW hexadecimal; convertido a texto, bytes basura | P2-HISTORIA (acto 3) |
| 2 | Descifrar con la función | Dato original | 5 050 de 5 050 coinciden con `ID-<cliente_id>`; IV distinto en cada cifrado | P2-HISTORIA (acto 3) |
| 3 | `USR_AUDITOR` no descifra y ve correo y teléfono redactados | Sin claro | Pendiente de sesión USR_AUDITOR | 032c |
| 4 | Tres contraseñas incorrectas bloquean la cuenta | Bloqueo | Perfiles con `FAILED_LOGIN_ATTEMPTS = 3` y `PASSWORD_LOCK_TIME = 1`; probado en el Avance 1 | 032a |
| 5 | Contraseña débil | Rechazo | `"debil"`: ORA-28219 (perfil obligatorio de ADB, menos de 8 bytes). `"Abcdefghij12"`: ORA-28003 de `ORA12C_STRONG_VERIFY_FUNCTION`. Se usó un usuario desechable que no llegó a crearse; los usuarios reales siguen `OPEN` | 032a |
| 6 | Usuario sin permiso | ORA-01031 | Pendiente de sesión USR_AUDITOR | 032c |
| 7 | Inyección SQL | Se trata como dato | `x' OR '1'='1` concatenado: 5 050 filas; como variable de enlace: 0. En un valor numérico: ORA-01722. `clientes` sigue con 5 050 | P2-HISTORIA (acto 7) |

## Aplicación (ADMIN): 031, 031b, 031c y 033

```
[proyectoufi] 031-cifrado.sql como ADMIN (2026-12-08T22:12:20Z)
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
[proyectoufi] 031b-cifrado-citari.sql como ADMIN (2026-12-08T22:12:41Z)
Session altered.
PL/SQL procedure successfully completed.
5,050 rows inserted.
Commit complete.
Function FN_DESCIFRAR_SENSIBLE compiled
View V_CLIENTES_SENSIBLES_DESCIFRADO created.
   FILAS_CIFRADAS 
_________________ 
             5050 
[proyectoufi] 031c-grants-roles.sql como ADMIN (2026-12-08T22:12:55Z)
OK: grants otorgados a ROL_SUPERADMIN.
PL/SQL procedure successfully completed.
GRANTEE           TABLE_NAME                         PRIVILEGE    
_________________ __________________________________ ____________ 
CITARI            PKG_CIFRADO                        EXECUTE      
ROL_SUPERADMIN    PKG_CIFRADO                        EXECUTE      
ROL_SUPERADMIN    V_CLIENTES_SENSIBLES_DESCIFRADO    SELECT       
[proyectoufi] 033-redaccion.sql como ADMIN (2026-12-08T22:13:04Z)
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
[proyectoufi] 032a-pruebas-seguridad-admin.sql como ADMIN (2026-12-08T22:13:21Z)
== Paso 1: cifrado en reposo de ADB (TDE)
TABLESPACE_NAME    ENCRYPTED    
__________________ ____________ 
DATA               YES          
DBFS_DATA          YES          
SAMPLESCHEMA       NO           
SYSAUX             YES          
SYSTEM             YES          
TEMP               YES          
UNDO_2259D         YES          
UNDO_C537E         YES          
8 rows selected. 
   TS# ENCRYPTIONALG    ENCRYPTEDTS    
______ ________________ ______________ 
     0 AES256           YES            
     1 AES256           YES            
     4 AES256           YES            
     5 AES256           YES            
     6 AES256           YES            
     9 AES256           YES            
    10 AES256           YES            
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
== Prueba 5a: contrasena corta con el perfil del proyecto (ADB aplica antes su perfil obligatorio: ORA-28219 o ORA-28003)
Error starting at line : 35 File @ /s/032a-pruebas-seguridad-admin.sql
In command -
CREATE USER usr_prueba_p2 IDENTIFIED BY "debil" PROFILE perfil_administrativo
Error report -
ORA-28219: password verification failed for mandatory profile
ORA-20000: password length less than 8 bytes
Help: https://docs.oracle.com/error-help/db/ora-28219/
== Prueba 5b: 12 caracteres con mayuscula, minuscula y digito, sin caracter especial (esperado ORA-28003 de la funcion del perfil)
Error starting at line : 37 File @ /s/032a-pruebas-seguridad-admin.sql
In command -
CREATE USER usr_prueba_p2 IDENTIFIED BY "Abcdefghij12" PROFILE perfil_administrativo
Error report -
ORA-28003: password verification for the specified password failed
ORA-20000: password must contain 2 or more uppercase characters
Help: https://docs.oracle.com/error-help/db/ora-28003/
== Comprobacion: el usuario desechable no existe (0 filas) y los usuarios reales siguen abiertos
   USR_PRUEBA_P2_EXISTE 
_______________________ 
                      0 
PL/SQL procedure successfully completed.
USERNAME          PROFILE                  ACCOUNT_STATUS    
_________________ ________________________ _________________ 
USR_AUDITOR       PERFIL_ADMINISTRATIVO    OPEN              
USR_DUENO         PERFIL_OPERATIVO         OPEN              
USR_SUPERADMIN    PERFIL_ADMINISTRATIVO    OPEN              
```

## P2-HISTORIA.sql, parte A (ADMIN)

```
TABLESPACE_NAME    ENCRYPTED    
__________________ ____________ 
DATA               YES          
DBFS_DATA          YES          
SAMPLESCHEMA       NO           
SYSAUX             YES          
SYSTEM             YES          
TEMP               YES          
UNDO_2259D         YES          
UNDO_C537E         YES          
PROTOCOLO    
____________ 
tcps         
PREFIJO       LARGO    FILAS 
__________ ________ ________ 
$2b$             60       50 
   CLIENTE_ID DOCUMENTO_IDENTIDAD_CIFRADO                                         
_____________ ___________________________________________________________________ 
            1 59C2C9B9FACCD5318F27931D8FB299CB4323D23F51C90C8B0E792FAC1D14F1D5    
            2 0B3B9EE0812770604922AAE5E6DF0C16EE4E073C07EB7DF4F7F3880AF047FCC7    
            3 FD1854622A38FBEEC668E4276B2AECDC08D308BC9343F4768C685995DE382775    
   CLIENTE_ID COMO_TEXTO    
_____________ _____________ 
            1 C#�Q��y/�     
            2 �<���         
IV                             
______________________________ 
IV distinto en cada cifrado    
   TOTAL    COINCIDEN 
________ ____________ 
    5050         5050 
USERNAME      AUTHENTICATION_TYPE    
_____________ ______________________ 
CITARI_SEC    NONE                   
   LLAVES    BYTES 
_________ ________ 
        1       32 
GRANTEE           TABLE_NAME                         PRIVILEGE    
_________________ __________________________________ ____________ 
CITARI            PKG_CIFRADO                        EXECUTE      
ROL_SUPERADMIN    PKG_CIFRADO                        EXECUTE      
ROL_SUPERADMIN    V_CLIENTES_SENSIBLES_DESCIFRADO    SELECT       
Error starting at line : 64 File @ /s/historia-a.sql
In command -
CREATE USER usr_demo_p2 IDENTIFIED BY "debil" PROFILE perfil_administrativo
Error report -
ORA-28219: password verification failed for mandatory profile
ORA-20000: password length less than 8 bytes
Help: https://docs.oracle.com/error-help/db/ora-28219/
Error starting at line : 65 File @ /s/historia-a.sql
In command -
CREATE USER usr_demo_p2 IDENTIFIED BY "Abcdefghij12" PROFILE perfil_administrativo
Error report -
ORA-28003: password verification for the specified password failed
ORA-20000: password must contain 2 or more uppercase characters
Help: https://docs.oracle.com/error-help/db/ora-28003/
   USR_DEMO_P2_EXISTE 
_____________________ 
                    0 
OBJECT_NAME           POLICY_NAME               ENABLE    EXPRESSION                                                 
_____________________ _________________________ _________ __________________________________________________________ 
CLIENTES_CORREOS      RED_CLIENTES_CORREOS      YES       SYS_CONTEXT('SYS_SESSION_ROLES','ROL_AUDITOR') = 'TRUE'    
CLIENTES_TELEFONOS    RED_CLIENTES_TELEFONOS    YES       SYS_CONTEXT('SYS_SESSION_ROLES','ROL_AUDITOR') = 'TRUE'    
Entrada: x' OR '1'='1
Concatenada al SQL (vulnerable): 5050 filas  <- devuelve todo
Variable de enlace (la que usamos): 0 filas  <- busca el texto literal
Error starting at line : 87 File @ /s/historia-a.sql
In command -
SELECT COUNT(*) FROM citari.clientes WHERE cliente_id = TO_NUMBER('1 OR 1=1; DROP TABLE clientes')
Error at Command Line : 87 Column : 67 File @ /s/historia-a.sql
Error report -
SQL Error: ORA-01722: invalid number
Help: https://docs.oracle.com/error-help/db/ora-01722/
   CLIENTES_INTACTOS 
____________________ 
                5050 
```

## P2-COMPLETO.sql (ADMIN), ejecución final de verificación

Segunda ejecución sobre la base ya configurada: confirma que el script es re-ejecutable (0 filas insertadas, llave sin cambios) y deja la salida lista para el informe. Los dos errores ORA-28219 y ORA-28003 son los esperados de la prueba 5.

```
[proyectoufi] P2-COMPLETO.sql como ADMIN (2026-12-08T22:23:10Z)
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
Session altered.
PL/SQL procedure successfully completed.
0 rows inserted.
Commit complete.
Function FN_DESCIFRAR_SENSIBLE compiled
View V_CLIENTES_SENSIBLES_DESCIFRADO created.
   FILAS_CIFRADAS 
_________________ 
             5050 
Session altered.
OK: grants otorgados a ROL_SUPERADMIN.
PL/SQL procedure successfully completed.
GRANTEE           TABLE_NAME                         PRIVILEGE    
_________________ __________________________________ ____________ 
CITARI            PKG_CIFRADO                        EXECUTE      
ROL_SUPERADMIN    PKG_CIFRADO                        EXECUTE      
ROL_SUPERADMIN    V_CLIENTES_SENSIBLES_DESCIFRADO    SELECT       
PL/SQL procedure successfully completed.
OBJECT_NAME           COLUMN_NAME    FUNCTION_TYPE       
_____________________ ______________ ___________________ 
CLIENTES_CORREOS      CORREO         REGEXP REDACTION    
CLIENTES_TELEFONOS    TELEFONO       REGEXP REDACTION    
OBJECT_NAME           POLICY_NAME               ENABLE    EXPRESSION                                                 
_____________________ _________________________ _________ __________________________________________________________ 
CLIENTES_CORREOS      RED_CLIENTES_CORREOS      YES       SYS_CONTEXT('SYS_SESSION_ROLES','ROL_AUDITOR') = 'TRUE'    
CLIENTES_TELEFONOS    RED_CLIENTES_TELEFONOS    YES       SYS_CONTEXT('SYS_SESSION_ROLES','ROL_AUDITOR') = 'TRUE'    
TABLESPACE_NAME    ENCRYPTED    
__________________ ____________ 
DATA               YES          
DBFS_DATA          YES          
SAMPLESCHEMA       NO           
SYSAUX             YES          
SYSTEM             YES          
TEMP               YES          
UNDO_2259D         YES          
UNDO_C537E         YES          
8 rows selected. 
   TS# ENCRYPTIONALG    ENCRYPTEDTS    
______ ________________ ______________ 
     0 AES256           YES            
     1 AES256           YES            
     4 AES256           YES            
     5 AES256           YES            
     6 AES256           YES            
     9 AES256           YES            
    10 AES256           YES            
7 rows selected. 
PROTOCOLO    AUTENTICACION    
____________ ________________ 
tcps         PASSWORD         
TABLA                 PREFIJO       LARGO    FILAS 
_____________________ __________ ________ ________ 
superadmins           $2b$             60       50 
duenos_de_dominios    $2b$             60       50 
USERNAME      AUTHENTICATION_TYPE    
_____________ ______________________ 
CITARI_SEC    NONE                   
GRANTEE           TABLE_NAME     PRIVILEGE    
_________________ ______________ ____________ 
CITARI            PKG_CIFRADO    EXECUTE      
ROL_SUPERADMIN    PKG_CIFRADO    EXECUTE      
no rows selected
PROFILE                  RESOURCE_NAME            LIMIT    
________________________ ________________________ ________ 
PERFIL_ADMINISTRATIVO    FAILED_LOGIN_ATTEMPTS    3        
PERFIL_ADMINISTRATIVO    PASSWORD_LOCK_TIME       1        
PERFIL_OPERATIVO         FAILED_LOGIN_ATTEMPTS    3        
PERFIL_OPERATIVO         PASSWORD_LOCK_TIME       1        
Error starting at line : 279 File @ /s/P2-COMPLETO.sql
In command -
CREATE USER usr_prueba_p2 IDENTIFIED BY "debil" PROFILE perfil_administrativo
Error report -
ORA-28219: password verification failed for mandatory profile
ORA-20000: password length less than 8 bytes
Help: https://docs.oracle.com/error-help/db/ora-28219/
Error starting at line : 281 File @ /s/P2-COMPLETO.sql
In command -
CREATE USER usr_prueba_p2 IDENTIFIED BY "Abcdefghij12" PROFILE perfil_administrativo
Error report -
ORA-28003: password verification for the specified password failed
ORA-20000: password must contain 2 or more uppercase characters
Help: https://docs.oracle.com/error-help/db/ora-28003/
   USR_PRUEBA_P2_EXISTE 
_______________________ 
                      0 
PL/SQL procedure successfully completed.
USERNAME          PROFILE                  ACCOUNT_STATUS    
_________________ ________________________ _________________ 
USR_AUDITOR       PERFIL_ADMINISTRATIVO    OPEN              
USR_DUENO         PERFIL_OPERATIVO         OPEN              
USR_SUPERADMIN    PERFIL_ADMINISTRATIVO    OPEN              
```
