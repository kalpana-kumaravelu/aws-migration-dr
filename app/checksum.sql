SELECT count(*) AS record_count,
       md5(string_agg(id::text || '|' || hostname || '|' || owner || '|' || status || '|' || location, E'\n' ORDER BY id)) AS checksum
FROM assets;