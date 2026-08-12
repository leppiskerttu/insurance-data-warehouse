-- All recorded versions of one customer (append-only satellite history).
SELECT h.customer_bk, s.city, s.email, s.load_dts,
       lead(s.load_dts, 1, 'infinity'::timestamptz)
         OVER (PARTITION BY s.customer_hk ORDER BY s.load_dts) AS valid_to
FROM raw_vault.hub_customer h JOIN raw_vault.sat_customer s USING (customer_hk)
WHERE h.customer_bk = 'C0000001' ORDER BY s.load_dts;

-- State known at a chosen warehouse timestamp (replace timestamp as needed).
SELECT DISTINCT ON (s.customer_hk) h.customer_bk, s.city, s.email, s.load_dts
FROM raw_vault.hub_customer h JOIN raw_vault.sat_customer s USING (customer_hk)
WHERE s.load_dts <= timestamptz '2026-08-12 12:00:00+00'
ORDER BY s.customer_hk, s.load_dts DESC;

