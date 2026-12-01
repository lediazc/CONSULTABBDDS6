-- Caso 1 -------------------

SELECT
    INITCAP(c.pnombre || ' ' || c.appaterno || NVL2(c.apmaterno, ' ' || c.apmaterno, '')) AS "Nombre Cliente",

    -- Se formatea el RUT de los clientes y la fecha de inscripción en MES-AÑO
    TO_CHAR(c.numrun, 'FM999G999G999') || '-' || UPPER(c.dvrun) AS "RUT Cliente",
    TO_CHAR(c.fecha_inscripcion, 'MON-YYYY')  AS "Fecha de inscripción",
    
    -- Asignación de zonas acorde a codigo de region de residencia   
    CASE
        WHEN r.cod_region IN (1, 2, 3, 4, 15) THEN 'Zona Norte'
        WHEN r.cod_region IN (5, 6, 7, 8, 13, 16) THEN 'Zona Centro'
        WHEN r.cod_region IN (9, 10, 11, 12, 14) THEN 'Zona Sur'
        ELSE 'Sin Clasificar'
    END AS "Zona cliente",
    
    tipc.nombre_tipo_cliente AS "Tipo cliente",
    -- Se cuentan la cantidad de transacciones por tarjeta
    COUNT(ttc.nro_transaccion) AS "Transacciones",
    tc.nro_tarjeta  AS "Número tarjeta",
    
    -- Se redondea y se formatean valores monetarios de cupo compra y cupo disponible
    TO_CHAR(ROUND(tc.cupo_compra), '$999G999G990') AS "Cupo compra",
    TO_CHAR(ROUND(tc.cupo_disp_compra), '$999G999G990') AS "Cupo disponible",
    
    -- Se calcula el % de disponibilidad gestionando valores 0
    NVL(ROUND((tc.cupo_disp_compra * 100)/NULLIF(tc.cupo_compra, 0)), 0) AS "Disponibilidad %"
    
FROM CLIENTE c

-- Se relaciona la tabla cliente con region y tipo de cliente
INNER JOIN REGION r ON c.cod_region = r.cod_region
INNER JOIN TIPO_CLIENTE tipc ON c.cod_tipo_cliente = tipc.cod_tipo_cliente

-- Se relaciona la tabla cliente con tarjeta cliente y transacciones asociadas
INNER JOIN TARJETA_CLIENTE tc ON c.numrun = tc.numrun
INNER JOIN TRANSACCION_TARJETA_CLIENTE ttc ON tc.nro_tarjeta = ttc.nro_tarjeta

-- Se filtra la consulta para obtener las transacciones correspondiente al año anterior de la consulta
WHERE EXTRACT(YEAR FROM ttc.fecha_transaccion) = EXTRACT(YEAR FROM SYSDATE) - 1

-- Se añade un filtro al WHERE para que se cumplan las condiciones requeridas
  AND tc.nro_tarjeta IN ( 
    -- Se obtienen las tarjetas que cumplen con el mínimo de transacciones solicitadas el año anterior de la consulta
    SELECT ttc1.nro_tarjeta
    FROM TRANSACCION_TARJETA_CLIENTE ttc1
    WHERE EXTRACT(YEAR FROM ttc1.fecha_transaccion) = EXTRACT(YEAR FROM SYSDATE) - 1
    GROUP BY ttc1.nro_tarjeta
    HAVING COUNT (ttc1.nro_transaccion) >= &min_transacciones
    -- Se obtienen únicamente las tarjetas que cumplen las 2 condiciones
    INTERSECT
    
    -- Se obtienen las tarjetas que tuvieron al menos un avance o super avance el año anterior a la consulta
    SELECT ttc2.nro_tarjeta
    FROM TRANSACCION_TARJETA_CLIENTE ttc2
    INNER JOIN TIPO_TRANSACCION_TARJETA tpt ON ttc2.cod_tptran_tarjeta = tpt.cod_tptran_tarjeta
    WHERE EXTRACT(YEAR FROM ttc2.fecha_transaccion) = EXTRACT(YEAR FROM SYSDATE) - 1
      AND UPPER(tpt.nombre_tptran_tarjeta) IN ('AVANCE EN EFECTIVO', 'SÚPER AVANCE EN EFECTIVO')
  )

GROUP BY
    c.pnombre,
    c.appaterno,
    c.apmaterno,
    c.numrun,
    c.dvrun,
    c.fecha_inscripcion,
    r.cod_region,
    tipc.nombre_tipo_cliente,
    tc.nro_tarjeta,
    tc.cupo_compra,
    tc.cupo_disp_compra

ORDER BY
    "Transacciones" DESC,
    "Zona cliente" ASC,
    "Nombre Cliente" ASC;
    
    
-- Caso 2 -------------------

-- Se insertan los registros obtenidos de la consulta en la tabla solicitada por el cliente
INSERT INTO RESUMEN_COMPRA_AVANCE_PUNTOS(RUN_CLIENTE, NOMBRE_CLIENTE, MONTO_COMPRAS_AVANCES, CATEGORIZACION_CLIENTE, PUNTOS)

SELECT 

    -- Se formatea el RUT de los clientes y se concatenan los nobmres de los clientes gestionando valores nulos
    TO_CHAR(c.numrun, 'FM999G999G999') || '-' || LOWER(c.dvrun) AS "RUN_CLIENTE",
    INITCAP(c.pnombre || NVL2(c.snombre, ' ' || c.snombre, '') || ' ' || c.appaterno || NVL2(c.apmaterno, ' ' || c.apmaterno, '')) AS "NOMBRE_CLIENTE",

    -- Se obtiene y formatea el monto total de las transacciones, se gestionan valores nulos
    TO_CHAR(NVL(SUM(ttc.monto_total_transaccion), 0), 'FM$999G999G990') AS "MONTO_COMPRAS_AVANCES",
    
    -- Se categorizan los clientes con respecto al monto de sus transacciones
    CASE
        WHEN NVL(SUM(ttc.monto_total_transaccion), 0) <= 99999  THEN 'SIN CATEGORIA'
        WHEN SUM(ttc.monto_total_transaccion) <= 1000000 THEN 'BRONCE'
        WHEN SUM(ttc.monto_total_transaccion) <= 4000000 THEN 'PLATA'
        WHEN SUM(ttc.monto_total_transaccion) <= 8000000 THEN 'SILVER'
        WHEN SUM(ttc.monto_total_transaccion) <= 15000000 THEN 'GOLD'
        ELSE 'PLATINUM'
    END AS "CATEGORIZACION_CLIENTE",
    
    -- Se inician los valores de la columna PUNTOS en 0 para su psoterior incremento
    0 AS "PUNTOS"
    
FROM CLIENTE c

-- Se relaciona la tabla cliente con las tarjetas asociadas
INNER JOIN TARJETA_CLIENTE tc ON c.numrun = tc.numrun

-- Se obtienen las transacciones del año anterior, incluyendo las tarjetas que no registraron transacciones
LEFT JOIN TRANSACCION_TARJETA_CLIENTE ttc ON tc.nro_tarjeta = ttc.nro_tarjeta
 AND EXTRACT(YEAR FROM ttc.fecha_transaccion) = EXTRACT(YEAR FROM SYSDATE) - 1
 
-- Se filtran los clientes inscritos durante los 10 años anteriores a la consulta 
WHERE EXTRACT(YEAR FROM c.fecha_inscripcion) BETWEEN EXTRACT (YEAR FROM SYSDATE) -10 AND EXTRACT(YEAR FROM SYSDATE) -1

GROUP BY
    c.numrun,
    c.dvrun,
    c.pnombre,
    c.snombre,
    c.appaterno,
    c.apmaterno;

-- Se consultan los registros ingresados ordenados alfabeticamente por nombre del cliente   
SELECT *
FROM RESUMEN_COMPRA_AVANCE_PUNTOS
ORDER BY nombre_cliente ASC;


-- Caso 3 -------------------

-- Se actualizan los puntos de los clientes que cumplen con las condiciones requeridas
UPDATE RESUMEN_COMPRA_AVANCE_PUNTOS rcap

    -- Se calculan 250 puntos por cada 1000 pesos del monto total de las transacciones, redondeando el resultando
    SET puntos = (
        SELECT ROUND(NVL(SUM(ttc.monto_total_transaccion), 0)/1000 * 250)
        
        FROM CLIENTE c

        -- Se relaciona la tabla cliente con las tarjetas y transacciones asociadas
        INNER JOIN TARJETA_CLIENTE tc ON c.numrun = tc.numrun
        INNER JOIN TRANSACCION_TARJETA_CLIENTE ttc ON tc.nro_tarjeta = ttc.nro_tarjeta
        
        --  Se relaciona el RUN del cliente con el registro de la tabla resumen
        WHERE TO_CHAR(c.numrun, 'FM999G999G990') || '-' || LOWER(c.dvrun) = rcap.run_cliente

          -- Se consideran únicamente las transacciones correspondientes al año anterior de la consulta 
          AND EXTRACT (YEAR FROM ttc.fecha_transaccion) = EXTRACT(YEAR FROM SYSDATE) - 1
        
        GROUP BY c.numrun
    )

-- Se excluyen los clientes que no poseen una categoria asignada
WHERE rcap.categorizacion_cliente <> 'SIN CATEGORIA'

  -- Se obtienen los clientes que poseen al menos una tarjeta con un cupo igual o superior a 1000000
  AND rcap.run_cliente IN (
    SELECT TO_CHAR(c.numrun, 'FM999G999G990') || '-' || LOWER(c.dvrun)
    
    FROM CLIENTE c
    INNER JOIN TARJETA_CLIENTE tc ON c.numrun = tc.numrun
    
    WHERE tc.cupo_compra >= 1000000
  );
  
  -- Se consultan los registros para verificar la actualización de los puntos
  SELECT *
  FROM RESUMEN_COMPRA_AVANCE_PUNTOS
  ORDER BY nombre_cliente ASC;
