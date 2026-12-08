-- Crea CITARI.CLIENTES_DATOS_SENSIBLES (documento de identidad cifrado) y la vista de descifrado.
-- Lo ejecuta CITARI o ADMIN (fija CURRENT_SCHEMA = CITARI: los objetos quedan en CITARI). Orden: 2 de 3 (despues de 031-cifrado.sql; antes de 031c-grants-roles.sql).
-- Re-ejecutable: solo inserta los clientes que aun no tienen fila. Documentos ficticios.
SET DEFINE OFF
WHENEVER SQLERROR EXIT FAILURE

ALTER SESSION SET CURRENT_SCHEMA = citari;

DECLARE
  v_n NUMBER;
BEGIN
  SELECT COUNT(*) INTO v_n FROM all_tables WHERE owner = 'CITARI' AND table_name = 'CLIENTES_DATOS_SENSIBLES';
  IF v_n = 0 THEN
    EXECUTE IMMEDIATE 'CREATE TABLE clientes_datos_sensibles (
        cliente_id                 NUMBER(10) NOT NULL,
        documento_identidad_cifrado RAW(128)  NOT NULL,
        creado_en                  TIMESTAMP DEFAULT SYS_EXTRACT_UTC(SYSTIMESTAMP) NOT NULL,
        CONSTRAINT pk_clientes_datos_sensibles PRIMARY KEY (cliente_id),
        CONSTRAINT fk_cds_cliente_id FOREIGN KEY (cliente_id) REFERENCES clientes(cliente_id))';
  END IF;
END;
/

-- Documento ficticio determinista por cliente (p. ej. ID-000000123), cifrado con IV aleatorio.
INSERT INTO clientes_datos_sensibles (cliente_id, documento_identidad_cifrado)
SELECT c.cliente_id, citari_sec.pkg_cifrado.cifrar('ID-' || LPAD(c.cliente_id, 9, '0'))
  FROM clientes c
 WHERE NOT EXISTS (SELECT 1 FROM clientes_datos_sensibles s WHERE s.cliente_id = c.cliente_id);
COMMIT;

-- Envoltorio propio de CITARI: la vista no llama directo al paquete de CITARI_SEC. Asi solo el dueno de la
-- vista necesita EXECUTE sobre CITARI_SEC.PKG_CIFRADO y al usuario final le basta el SELECT de la vista,
-- tanto en 19c como en 23ai/26ai (donde la llamada directa exige privilegio al usuario final, ORA-41900).
CREATE OR REPLACE FUNCTION fn_descifrar_sensible (p_cifrado IN RAW) RETURN VARCHAR2
  AUTHID DEFINER AS
BEGIN
  RETURN citari_sec.pkg_cifrado.descifrar(p_cifrado);
END fn_descifrar_sensible;
/

-- Vista con el dato descifrado; el SELECT se otorga solo a ROL_SUPERADMIN (031c).
CREATE OR REPLACE VIEW v_clientes_sensibles_descifrado AS
SELECT cliente_id,
       fn_descifrar_sensible(documento_identidad_cifrado) AS documento_identidad,
       creado_en
  FROM clientes_datos_sensibles;

SELECT COUNT(*) AS filas_cifradas FROM clientes_datos_sensibles;
