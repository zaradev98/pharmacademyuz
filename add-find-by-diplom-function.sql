-- =====================================================================
--  RPC: find_qr_by_diplom(num)
--  Eski sertifikat QR'lari ?d=DIPLOM bilan keladi.
--  Diplomni FAQAT RAQAM qismi bo'yicha qr_codes ичidan qidiradi
--  (bo'shliq / № / harf farqini hisobga olmaydi).
--  QrPublicView shu funksiyani chaqiradi.
-- =====================================================================
CREATE OR REPLACE FUNCTION find_qr_by_diplom(num text)
RETURNS SETOF qr_codes
LANGUAGE sql
STABLE
AS $$
  SELECT *
  FROM qr_codes
  WHERE is_active
    AND regexp_replace(COALESCE(qrcode_data->>'DIPLOM RAQAMI',''), '\D', '', 'g')
        = regexp_replace(COALESCE(num,''), '\D', '', 'g')
    AND regexp_replace(COALESCE(num,''), '\D', '', 'g') <> ''
  ORDER BY created_at DESC
  LIMIT 1;
$$;
