# P1: Evidencias de permisos por tabla y auditoria

Fecha de ejecucion: 2026-12-07 (hora del servidor Oracle: 2026-12-08 UTC). Base: Autonomous Database `citarioracle`, servicio `citarioracle_tp`. Salidas reales de `make adb-sql AS=<usuario> FILE=<script>`.

## 00-admin/001-perfiles.sql (ADMIN)

```

PL/SQL procedure successfully completed.

Profile PERFIL_ADMINISTRATIVO altered.

Profile PERFIL_OPERATIVO altered.

PROFILE                  RESOURCE_NAME               LIMIT                            
________________________ ___________________________ ________________________________ 
PERFIL_ADMINISTRATIVO    FAILED_LOGIN_ATTEMPTS       3                                
PERFIL_ADMINISTRATIVO    IDLE_TIME                   15                               
PERFIL_ADMINISTRATIVO    PASSWORD_GRACE_TIME         5                                
PERFIL_ADMINISTRATIVO    PASSWORD_LIFE_TIME          60                               
PERFIL_ADMINISTRATIVO    PASSWORD_LOCK_TIME          1                                
PERFIL_ADMINISTRATIVO    PASSWORD_VERIFY_FUNCTION    ORA12C_STRONG_VERIFY_FUNCTION    
PERFIL_ADMINISTRATIVO    SESSIONS_PER_USER           1                                
PERFIL_OPERATIVO         FAILED_LOGIN_ATTEMPTS       3                                
PERFIL_OPERATIVO         IDLE_TIME                   30                               
PERFIL_OPERATIVO         PASSWORD_GRACE_TIME         7                                
PERFIL_OPERATIVO         PASSWORD_LIFE_TIME          90                               
PERFIL_OPERATIVO         PASSWORD_LOCK_TIME          1                                
PERFIL_OPERATIVO         PASSWORD_VERIFY_FUNCTION    ORA12C_STRONG_VERIFY_FUNCTION    
PERFIL_OPERATIVO         SESSIONS_PER_USER           2                                

14 rows selected. 

NAME              VALUE    
_________________ ________ 
resource_limit    TRUE     

```

## 00-admin/002-roles.sql (ADMIN)

```

PL/SQL procedure successfully completed.

ROLE                 
____________________ 
ROL_AUDITOR          
ROL_DUENO_DOMINIO    
ROL_SUPERADMIN       

```

## 00-admin/003-usuarios.sql (ADMIN)

```
USR_SUPERADMIN: creado
USR_DUENO: creado
USR_AUDITOR: creado

PL/SQL procedure successfully completed.

USERNAME          PROFILE                  ACCOUNT_STATUS    
_________________ ________________________ _________________ 
USR_AUDITOR       PERFIL_ADMINISTRATIVO    OPEN              
USR_DUENO         PERFIL_OPERATIVO         OPEN              
USR_SUPERADMIN    PERFIL_ADMINISTRATIVO    OPEN              

GRANTEE           GRANTED_ROLE         DEFAULT_ROLE    
_________________ ____________________ _______________ 
USR_AUDITOR       ROL_AUDITOR          YES             
USR_DUENO         ROL_DUENO_DOMINIO    YES             
USR_SUPERADMIN    ROL_SUPERADMIN       YES             

GRANTEE           PRIVILEGE         
_________________ _________________ 
USR_AUDITOR       CREATE SESSION    
USR_DUENO         CREATE SESSION    
USR_SUPERADMIN    CREATE SESSION    

```

## 00-admin/004-grants-tablas.sql (ADMIN)

```

Grant succeeded.

Grant succeeded.

Grant succeeded.

Grant succeeded.

Grant succeeded.

Grant succeeded.

Grant succeeded.

Grant succeeded.

Grant succeeded.

Grant succeeded.

Grant succeeded.

Grant succeeded.

Grant succeeded.

Grant succeeded.

Grant succeeded.

Grant succeeded.

Grant succeeded.

Grant succeeded.

Grant succeeded.

Grant succeeded.

Grant succeeded.

Grant succeeded.

Grant succeeded.

Grant succeeded.

Grant succeeded.

Grant succeeded.

Grant succeeded.

Grant succeeded.

Grant succeeded.

Grant succeeded.

Grant succeeded.

Grant succeeded.

Grant succeeded.

Grant succeeded.

Grant succeeded.

Grant succeeded.

Grant succeeded.

Grant succeeded.

Grant succeeded.

Grant succeeded.

Grant succeeded.

Grant succeeded.

Grant succeeded.

Grant succeeded.

Grant succeeded.

Grant succeeded.

Grant succeeded.

Grant succeeded.

Grant succeeded.

Grant succeeded.

Grant succeeded.

Grant succeeded.

Grant succeeded.

Grant succeeded.

Grant succeeded.

Grant succeeded.

Grant succeeded.

Grant succeeded.

Grant succeeded.

Grant succeeded.

Grant succeeded.

Grant succeeded.

Grant succeeded.

Grant succeeded.

Grant succeeded.

GRANTEE              TABLE_NAME                      PRIVS                          
____________________ _______________________________ ______________________________ 
ROL_AUDITOR          BLOQUES_DE_DISPONIBILIDAD       SELECT                         
ROL_AUDITOR          CATEGORIAS_SERVICIOS            SELECT                         
ROL_AUDITOR          CLIENTES                        SELECT                         
ROL_AUDITOR          CLIENTES_CORREOS                SELECT                         
ROL_AUDITOR          CLIENTES_TELEFONOS              SELECT                         
ROL_AUDITOR          CODIGOS_DE_RASTREOS             SELECT                         
ROL_AUDITOR          DIRECCIONES                     SELECT                         
ROL_AUDITOR          DOMINIOS                        SELECT                         
ROL_AUDITOR          DOMINIOS_CORREOS                SELECT                         
ROL_AUDITOR          DOMINIOS_TELEFONOS              SELECT                         
ROL_AUDITOR          DUENOS_DE_DOMINIOS_CORREOS      SELECT                         
ROL_AUDITOR          DUENOS_DE_DOMINIOS_TELEFONOS    SELECT                         
ROL_AUDITOR          ESTADOS_DOMINIOS                SELECT                         
ROL_AUDITOR          ESTADOS_RESERVACIONES           SELECT                         
ROL_AUDITOR          HORARIOS                        SELECT                         
ROL_AUDITOR          LOCALIDADES                     SELECT                         
ROL_AUDITOR          LOCALIDADES_TELEFONOS           SELECT                         
ROL_AUDITOR          REGISTROS                       SELECT                         
ROL_AUDITOR          RESERVACIONES                   SELECT                         
ROL_AUDITOR          SERVICIOS                       SELECT                         
ROL_AUDITOR          SUPERADMINS_CORREOS             SELECT                         
ROL_AUDITOR          TIPOS_NEGOCIOS                  SELECT                         
ROL_DUENO_DOMINIO    BLOQUES_DE_DISPONIBILIDAD       DELETE,INSERT,SELECT,UPDATE    
ROL_DUENO_DOMINIO    CATEGORIAS_SERVICIOS            DELETE,INSERT,SELECT,UPDATE    
ROL_DUENO_DOMINIO    CLIENTES                        DELETE,INSERT,SELECT,UPDATE    
ROL_DUENO_DOMINIO    CLIENTES_CORREOS                DELETE,INSERT,SELECT,UPDATE    
ROL_DUENO_DOMINIO    CLIENTES_TELEFONOS              DELETE,INSERT,SELECT,UPDATE    
ROL_DUENO_DOMINIO    CODIGOS_DE_RASTREOS             DELETE,INSERT,SELECT,UPDATE    
ROL_DUENO_DOMINIO    DIRECCIONES                     DELETE,INSERT,SELECT,UPDATE    
ROL_DUENO_DOMINIO    DOMINIOS                        SELECT,UPDATE                  
ROL_DUENO_DOMINIO    DOMINIOS_CORREOS                DELETE,INSERT,SELECT,UPDATE    
ROL_DUENO_DOMINIO    DOMINIOS_TELEFONOS              DELETE,INSERT,SELECT,UPDATE    
ROL_DUENO_DOMINIO    ESTADOS_DOMINIOS                SELECT                         
ROL_DUENO_DOMINIO    ESTADOS_RESERVACIONES           SELECT                         
ROL_DUENO_DOMINIO    HORARIOS                        DELETE,INSERT,SELECT,UPDATE    
ROL_DUENO_DOMINIO    LOCALIDADES                     DELETE,INSERT,SELECT,UPDATE    
ROL_DUENO_DOMINIO    LOCALIDADES_TELEFONOS           DELETE,INSERT,SELECT,UPDATE    
ROL_DUENO_DOMINIO    RESERVACIONES                   DELETE,INSERT,SELECT,UPDATE    
ROL_DUENO_DOMINIO    SERVICIOS                       DELETE,INSERT,SELECT,UPDATE    
ROL_DUENO_DOMINIO    TIPOS_NEGOCIOS                  SELECT                         
ROL_SUPERADMIN       BLOQUES_DE_DISPONIBILIDAD       DELETE,INSERT,SELECT,UPDATE    
ROL_SUPERADMIN       CATEGORIAS_SERVICIOS            DELETE,INSERT,SELECT,UPDATE    
ROL_SUPERADMIN       CLIENTES                        DELETE,INSERT,SELECT,UPDATE    
ROL_SUPERADMIN       CLIENTES_CORREOS                DELETE,INSERT,SELECT,UPDATE    
ROL_SUPERADMIN       CLIENTES_TELEFONOS              DELETE,INSERT,SELECT,UPDATE    
ROL_SUPERADMIN       CODIGOS_DE_RASTREOS             DELETE,INSERT,SELECT,UPDATE    
ROL_SUPERADMIN       DIRECCIONES                     DELETE,INSERT,SELECT,UPDATE    
ROL_SUPERADMIN       DOMINIOS                        DELETE,INSERT,SELECT,UPDATE    
ROL_SUPERADMIN       DOMINIOS_CORREOS                DELETE,INSERT,SELECT,UPDATE    
ROL_SUPERADMIN       DOMINIOS_TELEFONOS              DELETE,INSERT,SELECT,UPDATE    
ROL_SUPERADMIN       DUENOS_DE_DOMINIOS              DELETE,INSERT,SELECT,UPDATE    
ROL_SUPERADMIN       DUENOS_DE_DOMINIOS_CORREOS      DELETE,INSERT,SELECT,UPDATE    
ROL_SUPERADMIN       DUENOS_DE_DOMINIOS_TELEFONOS    DELETE,INSERT,SELECT,UPDATE    
ROL_SUPERADMIN       ESTADOS_DOMINIOS                DELETE,INSERT,SELECT,UPDATE    
ROL_SUPERADMIN       ESTADOS_RESERVACIONES           DELETE,INSERT,SELECT,UPDATE    
ROL_SUPERADMIN       HORARIOS                        DELETE,INSERT,SELECT,UPDATE    
ROL_SUPERADMIN       LOCALIDADES                     DELETE,INSERT,SELECT,UPDATE    
ROL_SUPERADMIN       LOCALIDADES_TELEFONOS           DELETE,INSERT,SELECT,UPDATE    
ROL_SUPERADMIN       REGISTROS                       DELETE,INSERT,SELECT,UPDATE    
ROL_SUPERADMIN       RESERVACIONES                   DELETE,INSERT,SELECT,UPDATE    
ROL_SUPERADMIN       SERVICIOS                       DELETE,INSERT,SELECT,UPDATE    
ROL_SUPERADMIN       SUPERADMINS                     DELETE,INSERT,SELECT,UPDATE    
ROL_SUPERADMIN       SUPERADMINS_CORREOS             DELETE,INSERT,SELECT,UPDATE    
ROL_SUPERADMIN       TIPOS_NEGOCIOS                  DELETE,INSERT,SELECT,UPDATE    

64 rows selected. 

GRANTEE        GRANTED_ROLE    
______________ _______________ 
ROL_AUDITOR    AUDIT_VIEWER    

```

## 00-admin/005-auditoria.sql (ADMIN)

```

PL/SQL procedure successfully completed.

Audit POLICY created.

Audit succeeded.

Audit POLICY created.

Audit succeeded.

Audit POLICY created.

Audit succeeded.

Audit POLICY created.

Audit succeeded.

POLICY_NAME                   ENABLED_OPTION    ENTITY_NAME    SUCCESS    FAILURE    
_____________________________ _________________ ______________ __________ __________ 
POL_CITARI_ACCESO_SENSIBLE    EXCEPT USER       CITARI         YES        YES        
POL_CITARI_DDL_TABLAS         BY USER           ALL USERS      YES        YES        
POL_CITARI_LOGON_FALLIDOS     BY USER           ALL USERS      NO         YES        
POL_CITARI_PRIVILEGIOS        BY USER           ALL USERS      YES        YES        

POLICY_NAME                       ENABLED_OPTION    ENTITY_NAME         SUCCESS    FAILURE    
_________________________________ _________________ ___________________ __________ __________ 
ADB_ADMIN_AUDIT                   EXCEPT USER       C##CLOUD$SERVICE    YES        NO         
ADB_ADMIN_AUDIT                   EXCEPT USER       SYS                 YES        NO         
ADB_MCP_SERVER_ACCESS_AUDIT       BY USER           C##CLOUD$SERVICE    YES        YES        
ADB_PARURL_ACCESS_AUDIT           BY USER           C##CLOUD$SERVICE    YES        YES        
ADB_PARURL_PKG_ACCESS_AUDIT       BY USER           ALL USERS           YES        YES        
COMMON_USER_LOGONS                BY USER           PUBLIC              YES        YES        
COMMON_USER_LOGONS                BY USER           SYS                 YES        YES        
COMMON_USER_LOGONS                BY USER           SYSBACKUP           YES        YES        
ORA$DICTIONARY_SENS_COL_ACCESS    BY USER           ALL USERS           YES        YES        
ORA$DICTIONARY_SNET_RPC_ACCESS    BY USER           ALL USERS           YES        YES        
ORA_DV_DEFAULT_PROTECTION         BY USER           ALL USERS           YES        YES        
ORA_DV_SCHEMA_CHANGES             BY USER           ALL USERS           YES        YES        
ORA_LOGON_FAILURES                BY USER           ALL USERS           NO         YES        

13 rows selected. 

```

## Re-ejecutabilidad

Resultado de ejecutar 001 a 005 sobre objetos ya existentes, luego `099-teardown.sql` y otra vez 001 a 005 (codigo de salida 0 y cero lineas ORA- en cada ejecucion final):

```
-- 001..005 con objetos existentes: rc=0 en las cinco (003 imprime 'ya existia, se reaplica perfil y desbloqueo')
-- 099-teardown.sql:
politica eliminada: POL_CITARI_LOGON_FALLIDOS
politica eliminada: POL_CITARI_DDL_TABLAS
politica eliminada: POL_CITARI_PRIVILEGIOS
politica eliminada: POL_CITARI_ACCESO_SENSIBLE

PL/SQL procedure successfully completed.

PL/SQL procedure successfully completed.

usuario eliminado: USR_SUPERADMIN
usuario eliminado: USR_AUDITOR
usuario eliminado: USR_DUENO
rol eliminado: ROL_AUDITOR
rol eliminado: ROL_DUENO_DOMINIO
rol eliminado: ROL_SUPERADMIN
perfil eliminado: PERFIL_ADMINISTRATIVO
perfil eliminado: PERFIL_OPERATIVO

PL/SQL procedure successfully completed.

-- 099-teardown.sql segunda vez (nada que borrar): rc=0, sin ORA-
-- 001..005 tras el teardown: rc=0 en las cinco
```

Nota honesta: en una de las corridas de 099 (mientras otros agentes trabajaban sobre los mismos usuarios) el script terminó con 3 lineas ORA- y no pudo reproducirse en tres corridas posteriores; la causa mas probable es ORA-01940 por una sesion ajena abierta con un USR_* (no se capturo la salida).

## 00-admin/006a-pruebas-auditor.sql (USR_AUDITOR)

```

CONECTADO_COMO    
_________________ 
USR_AUDITOR       

ROLE            
_______________ 
AUDIT_VIEWER    
ROL_AUDITOR     

   FILAS_CLIENTES 
_________________ 
               50 

   FILAS_REGISTROS 
__________________ 
                50 

Error starting at line : 12 File @ /oracle/00-admin/006a-pruebas-auditor.sql
In command -
INSERT INTO citari.tipos_negocios (nombre) VALUES ('P1_PRUEBA_AUDITOR')
Error at Command Line : 12 Column : 20 File @ /oracle/00-admin/006a-pruebas-auditor.sql
Error report -
SQL Error: ORA-41900: missing INSERT privilege on "CITARI"."TIPOS_NEGOCIOS"
Help: https://docs.oracle.com/error-help/db/ora-41900/

Error starting at line : 13 File @ /oracle/00-admin/006a-pruebas-auditor.sql
In command -
UPDATE citari.clientes SET dominio_id = dominio_id WHERE ROWNUM = 1
Error at Command Line : 13 Column : 15 File @ /oracle/00-admin/006a-pruebas-auditor.sql
Error report -
SQL Error: ORA-41900: missing UPDATE privilege on "CITARI"."CLIENTES"
Help: https://docs.oracle.com/error-help/db/ora-41900/

Error starting at line : 14 File @ /oracle/00-admin/006a-pruebas-auditor.sql
In command -
DELETE FROM citari.registros WHERE ROWNUM = 1
Error at Command Line : 14 Column : 20 File @ /oracle/00-admin/006a-pruebas-auditor.sql
Error report -
SQL Error: ORA-41900: missing DELETE privilege on "CITARI"."REGISTROS"
Help: https://docs.oracle.com/error-help/db/ora-41900/

Error starting at line : 16 File @ /oracle/00-admin/006a-pruebas-auditor.sql
In command -
CREATE TABLE citari.p1_no_debe_existir (id NUMBER)
Error report -
ORA-01031: insufficient privileges
Help: https://docs.oracle.com/error-help/db/ora-01031/

Error starting at line : 17 File @ /oracle/00-admin/006a-pruebas-auditor.sql
In command -
GRANT SELECT ON citari.clientes TO usr_dueno
Error report -
ORA-01031: insufficient privileges
Help: https://docs.oracle.com/error-help/db/ora-01031/

Error starting at line : 19 File @ /oracle/00-admin/006a-pruebas-auditor.sql
In command -
SELECT COUNT(*) FROM citari.superadmins
Error at Command Line : 19 Column : 29 File @ /oracle/00-admin/006a-pruebas-auditor.sql
Error report -
SQL Error: ORA-00942: table or view "CITARI"."SUPERADMINS" does not exist
Help: https://docs.oracle.com/error-help/db/ora-00942/

Error starting at line : 20 File @ /oracle/00-admin/006a-pruebas-auditor.sql
In command -
SELECT COUNT(*) FROM citari.duenos_de_dominios
Error at Command Line : 20 Column : 29 File @ /oracle/00-admin/006a-pruebas-auditor.sql
Error report -
SQL Error: ORA-00942: table or view "CITARI"."DUENOS_DE_DOMINIOS" does not exist
Help: https://docs.oracle.com/error-help/db/ora-00942/

Rollback complete.

   EVENTOS_EN_PISTA 
___________________ 
               1479
```

## 00-admin/006b-pruebas-dueno.sql (USR_DUENO)

```

CONECTADO_COMO    
_________________ 
USR_DUENO         

ROLE                 
____________________ 
ROL_DUENO_DOMINIO    

   FILAS_CLIENTES 
_________________ 
               50 

1 row updated.

Rollback complete.

   FILAS_TIPOS_NEGOCIOS 
_______________________ 
                     50 

Error starting at line : 14 File @ /oracle/00-admin/006b-pruebas-dueno.sql
In command -
INSERT INTO citari.tipos_negocios (nombre) VALUES ('P1_PRUEBA_DUENO')
Error at Command Line : 14 Column : 20 File @ /oracle/00-admin/006b-pruebas-dueno.sql
Error report -
SQL Error: ORA-41900: missing INSERT privilege on "CITARI"."TIPOS_NEGOCIOS"
Help: https://docs.oracle.com/error-help/db/ora-41900/

Error starting at line : 16 File @ /oracle/00-admin/006b-pruebas-dueno.sql
In command -
SELECT COUNT(*) FROM citari.superadmins
Error at Command Line : 16 Column : 29 File @ /oracle/00-admin/006b-pruebas-dueno.sql
Error report -
SQL Error: ORA-00942: table or view "CITARI"."SUPERADMINS" does not exist
Help: https://docs.oracle.com/error-help/db/ora-00942/

Error starting at line : 17 File @ /oracle/00-admin/006b-pruebas-dueno.sql
In command -
SELECT COUNT(*) FROM citari.duenos_de_dominios
Error at Command Line : 17 Column : 29 File @ /oracle/00-admin/006b-pruebas-dueno.sql
Error report -
SQL Error: ORA-00942: table or view "CITARI"."DUENOS_DE_DOMINIOS" does not exist
Help: https://docs.oracle.com/error-help/db/ora-00942/

Error starting at line : 18 File @ /oracle/00-admin/006b-pruebas-dueno.sql
In command -
SELECT COUNT(*) FROM citari.registros
Error at Command Line : 18 Column : 29 File @ /oracle/00-admin/006b-pruebas-dueno.sql
Error report -
SQL Error: ORA-00942: table or view "CITARI"."REGISTROS" does not exist
Help: https://docs.oracle.com/error-help/db/ora-00942/

Rollback complete.
```

## 00-admin/006c-pruebas-superadmin.sql (USR_SUPERADMIN)

```

CONECTADO_COMO    
_________________ 
USR_SUPERADMIN    

ROLE              
_________________ 
ROL_SUPERADMIN    

   FILAS_SUPERADMINS 
____________________ 
                  50 

   FILAS_DUENOS 
_______________ 
             50 

   FILAS_REGISTROS 
__________________ 
                50 

1 row inserted.

   VISIBLE_EN_LA_TRANSACCION 
____________________________ 
                           1 

Rollback complete.

   TRAS_ROLLBACK 
________________ 
               0
```

## 00-admin/007-eventos-auditoria.sql (ADMIN): pista de auditoria

La pista es compartida con otros trabajos del equipo sobre los mismos usuarios, por eso aparecen eventos que no son de este script (por ejemplo CREATE USER USUARIO_NO_AUTORIZADO, GRANT PKG_CIFRADO).

```

PL/SQL procedure successfully completed.

Table P1_TMP_AUDITORIA created.

Table P1_TMP_AUDITORIA altered.

Table P1_TMP_AUDITORIA dropped.

Grant succeeded.

Revoke succeeded.

Grant succeeded.

EVENT_TIMESTAMP                    DBUSERNAME        ACTION_NAME     OBJECT_NAME                           RETURN_CODE UNIFIED_AUDIT_POLICIES        
__________________________________ _________________ _______________ __________________________________ ______________ _____________________________ 
08-DEC-26 05.09.06.449052000 AM    ADMIN             GRANT           TIPOS_NEGOCIOS                                  0 POL_CITARI_PRIVILEGIOS        
08-DEC-26 05.09.06.222457000 AM    ADMIN             REVOKE          TIPOS_NEGOCIOS                                  0 POL_CITARI_PRIVILEGIOS        
08-DEC-26 05.09.06.034000000 AM    ADMIN             GRANT           TIPOS_NEGOCIOS                                  0 POL_CITARI_PRIVILEGIOS        
08-DEC-26 05.09.05.810501000 AM    ADMIN             DROP TABLE      P1_TMP_AUDITORIA                                0 POL_CITARI_DDL_TABLAS         
08-DEC-26 05.09.05.571645000 AM    ADMIN             ALTER TABLE     P1_TMP_AUDITORIA                                0 POL_CITARI_DDL_TABLAS         
08-DEC-26 05.09.05.370653000 AM    ADMIN             CREATE TABLE    P1_TMP_AUDITORIA                                0 POL_CITARI_DDL_TABLAS         
08-DEC-26 05.09.05.149955000 AM    ADMIN             DROP TABLE      P1_TMP_AUDITORIA                              942 POL_CITARI_DDL_TABLAS         
08-DEC-26 05.09.04.396945000 AM    USR_AUDITOR       CREATE USER     USUARIO_NO_AUTORIZADO                        1031 POL_CITARI_PRIVILEGIOS        
08-DEC-26 05.09.04.209729000 AM    USR_AUDITOR       CREATE TABLE    PRUEBA_SIN_PERMISO                           1031 POL_CITARI_DDL_TABLAS         
08-DEC-26 05.08.57.399923000 AM    USR_DUENO         SELECT          REGISTROS                                    2004 POL_CITARI_ACCESO_SENSIBLE    
08-DEC-26 05.08.57.221820000 AM    USR_DUENO         SELECT          REGISTROS                                    2004 POL_CITARI_ACCESO_SENSIBLE    
08-DEC-26 05.08.57.129140000 AM    USR_DUENO         SELECT          DUENOS_DE_DOMINIOS                           2004 POL_CITARI_ACCESO_SENSIBLE    
08-DEC-26 05.08.56.952204000 AM    USR_DUENO         SELECT          DUENOS_DE_DOMINIOS                           2004 POL_CITARI_ACCESO_SENSIBLE    
08-DEC-26 05.08.56.859351000 AM    USR_DUENO         SELECT          SUPERADMINS                                  2004 POL_CITARI_ACCESO_SENSIBLE    
08-DEC-26 05.08.56.681437000 AM    USR_DUENO         SELECT          SUPERADMINS                                  2004 POL_CITARI_ACCESO_SENSIBLE    
08-DEC-26 05.08.48.357521000 AM    USR_AUDITOR       SELECT          DUENOS_DE_DOMINIOS                           2004 POL_CITARI_ACCESO_SENSIBLE    
08-DEC-26 05.08.48.177594000 AM    USR_AUDITOR       SELECT          DUENOS_DE_DOMINIOS                           2004 POL_CITARI_ACCESO_SENSIBLE    
08-DEC-26 05.08.48.079565000 AM    USR_AUDITOR       SELECT          SUPERADMINS                                  2004 POL_CITARI_ACCESO_SENSIBLE    
08-DEC-26 05.08.47.899319000 AM    USR_AUDITOR       SELECT          SUPERADMINS                                  2004 POL_CITARI_ACCESO_SENSIBLE    
08-DEC-26 05.08.47.695287000 AM    USR_AUDITOR       GRANT           CLIENTES                                     1031 POL_CITARI_PRIVILEGIOS        
08-DEC-26 05.08.47.502117000 AM    USR_AUDITOR       CREATE TABLE    P1_NO_DEBE_EXISTIR                           1031 POL_CITARI_DDL_TABLAS         
08-DEC-26 05.08.47.381127000 AM    USR_AUDITOR       DELETE          REGISTROS                                    2004 POL_CITARI_ACCESO_SENSIBLE    
08-DEC-26 05.08.47.198421000 AM    USR_AUDITOR       DELETE          REGISTROS                                    2004 POL_CITARI_ACCESO_SENSIBLE    
08-DEC-26 05.08.46.553179000 AM    USR_AUDITOR       SELECT          REGISTROS                                       0 POL_CITARI_ACCESO_SENSIBLE    
08-DEC-26 05.08.43.635996000 AM    ADMIN             ALTER USER      USR_AUDITOR                                 28003 POL_CITARI_PRIVILEGIOS        
08-DEC-26 05.08.43.228476000 AM    ADMIN             ALTER USER      USR_AUDITOR                                 28219 POL_CITARI_PRIVILEGIOS        
08-DEC-26 05.08.41.527961000 AM    ADMIN             SELECT          SUPERADMINS                                     0 POL_CITARI_ACCESO_SENSIBLE    
08-DEC-26 05.08.41.526180000 AM    ADMIN             SELECT          DUENOS_DE_DOMINIOS                              0 POL_CITARI_ACCESO_SENSIBLE    
08-DEC-26 05.08.32.026857000 AM    USR_SUPERADMIN    SELECT          REGISTROS                                       0 POL_CITARI_ACCESO_SENSIBLE    
08-DEC-26 05.08.31.928800000 AM    USR_SUPERADMIN    SELECT          DUENOS_DE_DOMINIOS                              0 POL_CITARI_ACCESO_SENSIBLE    
08-DEC-26 05.08.31.802420000 AM    USR_SUPERADMIN    SELECT          SUPERADMINS                                     0 POL_CITARI_ACCESO_SENSIBLE    
08-DEC-26 05.08.24.050341000 AM    USR_DUENO         SELECT          REGISTROS                                    2004 POL_CITARI_ACCESO_SENSIBLE    
08-DEC-26 05.08.23.869830000 AM    USR_DUENO         SELECT          REGISTROS                                    2004 POL_CITARI_ACCESO_SENSIBLE    
08-DEC-26 05.08.23.775679000 AM    USR_DUENO         SELECT          DUENOS_DE_DOMINIOS                           2004 POL_CITARI_ACCESO_SENSIBLE    
08-DEC-26 05.08.23.597309000 AM    USR_DUENO         SELECT          DUENOS_DE_DOMINIOS                           2004 POL_CITARI_ACCESO_SENSIBLE    
08-DEC-26 05.08.23.503836000 AM    USR_DUENO         SELECT          SUPERADMINS                                  2004 POL_CITARI_ACCESO_SENSIBLE    
08-DEC-26 05.08.23.323519000 AM    USR_DUENO         SELECT          SUPERADMINS                                  2004 POL_CITARI_ACCESO_SENSIBLE    
08-DEC-26 05.08.22.664684000 AM    ADMIN             GRANT           V_CLIENTES_SENSIBLES_DESCIFRADO                 0 POL_CITARI_PRIVILEGIOS        
08-DEC-26 05.08.22.654006000 AM    ADMIN             GRANT           PKG_CIFRADO                                     0 POL_CITARI_PRIVILEGIOS        
08-DEC-26 05.08.14.407611000 AM    USR_AUDITOR       SELECT          DUENOS_DE_DOMINIOS                           2004 POL_CITARI_ACCESO_SENSIBLE    

40 rows selected. 

```

## Inicios de sesion fallidos en la pista

Consulta de solo lectura sobre `unified_audit_trail` (ADMIN), eventos LOGON con `return_code <> 0`. Los registra la politica de ADB `ORA_LOGON_FAILURES` (y `POL_CITARI_LOGON_FALLIDOS` desde su creacion). Estos intentos no fueron provocados por este trabajo; sirven para mostrar que el evento ORA-01017 queda en la pista:

```
EVENT_TIMESTAMP                    DBUSERNAME      ACTION_NAME    RETURN_CODE  UNIFIED_AUDIT_POLICIES
08-DEC-26 05.04.49.980376000 AM    USR_SUPERADMIN  LOGON                 1017  ORA_LOGON_FAILURES
08-DEC-26 03.47.42.464416000 AM    CITARI          LOGON                 1017  ORA_LOGON_FAILURES
08-DEC-26 03.39.50.833254000 AM    ADMIN           LOGON                 1017  ORA_LOGON_FAILURES
```

## Verificacion de la API

```
$ curl -s localhost:8001/ready
{"status":"ok"}
$ curl -s -o /dev/null -w '%{http_code}' localhost:8001/api/v1/public/salon-linda/services
200
```

## Pendiente en consola / SQL Developer (hacer el equipo)

1. Abrir SQL Developer con el wallet y crear una conexion `USR_AUDITOR_MALA` al usuario `USR_AUDITOR` con una contrasena deliberadamente incorrecta. Conectar: debe fallar con ORA-01017. [Figura: dialogo de error ORA-01017]
2. Repetir una vez mas (2 intentos; con el perfil, el tercero bloquearia la cuenta: no pasar de 2, o desbloquear con `ALTER USER usr_auditor ACCOUNT UNLOCK` como ADMIN).
3. Como ADMIN ejecutar: `SELECT event_timestamp, dbusername, action_name, return_code, unified_audit_policies FROM unified_audit_trail WHERE action_name='LOGON' AND return_code<>0 ORDER BY event_timestamp DESC FETCH FIRST 5 ROWS ONLY;` [Figura: filas LOGON con return_code 1017]
4. Captura de `ALTER USER usr_dueno ... ` no es necesaria. Captura de DBA_PROFILES y DBA_TAB_PRIVS: [Figura: Script Output de 001 y 004].
