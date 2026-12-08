-- Data Redaction: ROL_AUDITOR ve parcial el correo y el telefono de clientes; CITARI y ROL_SUPERADMIN en claro.
-- Lo ejecuta ADMIN. Orden: independiente de 031 (puede ejecutarse antes o despues de crear ROL_AUDITOR).
-- Re-ejecutable: elimina la politica si existe y la vuelve a crear.
SET DEFINE OFF
SET SERVEROUTPUT ON
WHENEVER SQLERROR EXIT FAILURE

DECLARE
  PROCEDURE quitar(p_tabla VARCHAR2) IS
  BEGIN
    DBMS_REDACT.DROP_POLICY(object_schema => 'CITARI', object_name => p_tabla, policy_name => 'RED_' || p_tabla);
  EXCEPTION WHEN OTHERS THEN
    IF SQLCODE NOT IN (-28068, -28067, -28064) THEN RAISE; END IF;  -- no existe la politica
  END;
BEGIN
  quitar('CLIENTES_CORREOS');
  quitar('CLIENTES_TELEFONOS');

  DBMS_REDACT.ADD_POLICY(
    object_schema => 'CITARI', object_name => 'CLIENTES_CORREOS', column_name => 'CORREO',
    policy_name => 'RED_CLIENTES_CORREOS',
    function_type => DBMS_REDACT.REGEXP,
    regexp_pattern => DBMS_REDACT.RE_PATTERN_EMAIL_ADDRESS,
    regexp_replace_string => DBMS_REDACT.RE_REDACT_EMAIL_NAME,
    expression => 'SYS_CONTEXT(''SYS_SESSION_ROLES'',''ROL_AUDITOR'') = ''TRUE''');

  -- Telefono: se conservan los ultimos 4 caracteres.
  DBMS_REDACT.ADD_POLICY(
    object_schema => 'CITARI', object_name => 'CLIENTES_TELEFONOS', column_name => 'TELEFONO',
    policy_name => 'RED_CLIENTES_TELEFONOS',
    function_type => DBMS_REDACT.REGEXP,
    regexp_pattern => '^.*(.{4})$',
    regexp_replace_string => '****\1',
    expression => 'SYS_CONTEXT(''SYS_SESSION_ROLES'',''ROL_AUDITOR'') = ''TRUE''');
END;
/

SELECT object_name, column_name, function_type FROM redaction_columns ORDER BY 1;
SELECT object_name, policy_name, enable, expression FROM redaction_policies ORDER BY 1;
