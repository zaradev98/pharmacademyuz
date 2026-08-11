-- =====================================================================
--  MIGRATSIYA: process.qr_text  ->  qr_codes.qrcode_data
--  Eski sertifikatlarni qr_codes jadvaliga bir martalik ko'chirish.
--  process.qr_text ga TEGILMAYDI. Faqat qr_codes ga qo'shiladi.
--  Ketma-ket ishga tushiring: 0 -> 1 (preview) -> 2 (insert).
-- =====================================================================


-- ===== 0. TEKSHIRUV: nechta qator JSON / text formatda? =====
-- Faqat JSON formatdagilar ko'chiriladi. Text-format ('1. F.I.SH: ...')
-- bo'lsa, alohida hal qilamiz (natijani menga ayting).
SELECT
  count(*) FILTER (WHERE qr_text LIKE '{%') AS json_format,
  count(*) FILTER (WHERE qr_text NOT LIKE '{%') AS text_format,
  count(*)                                       AS jami
FROM process;


-- ===== 1. PREVIEW (HECH NARSA YOZMAYDI) =====
-- Qanday qrcode_data yasalishini ko'rib chiqing. To'g'ri bo'lsa 2-ga o'ting.
WITH src AS (
  SELECT p.id, p.created_at, p.qr_text::jsonb AS j
  FROM process p
  WHERE p.qr_text LIKE '{%'
)
SELECT
  id,
  (extract(epoch FROM created_at) * 1000)::bigint AS yangi_qr_code_id,
  j->>'diplomaNumber' AS diplom,
  jsonb_strip_nulls(jsonb_build_object(
    'F.I.SH',                NULLIF(j->>'fullName',''),
    'PASPORT MA''LUMOTLARI', NULLIF(j->>'passport',''),
    'SERTIFIKAT RAQAMI',     NULLIF(j->>'certificateNumber',''),
    'QAYD RAQAMI',           NULLIF(j->>'registrationNumber',''),
    'DIPLOM RAQAMI',         NULLIF(j->>'diplomaNumber',''),
    'YO''NALISH NOMI',       NULLIF(j->>'organizationName',''),
    'MUDDATI',
       CASE
         WHEN j->>'validFrom' ~ '^\d{4}-\d{2}-\d{2}$' AND j->>'validTo' ~ '^\d{4}-\d{2}-\d{2}$'
           THEN to_char((j->>'validFrom')::date,'DD.MM.YYYY')||'-'||to_char((j->>'validTo')::date,'DD.MM.YYYY')
         WHEN NULLIF(j->>'validFrom','') IS NOT NULL AND NULLIF(j->>'validTo','') IS NOT NULL
           THEN (j->>'validFrom')||'-'||(j->>'validTo')
         ELSE NULL
       END,
    'AMAL QILISH MUDDATI',   NULLIF(j->>'durationYears',''),
    'MALAKA OSHIRISH SOATI', NULLIF(j->>'hours',''),
    'BERILGAN SANA',
       CASE
         WHEN j->>'issueDate' ~ '^\d{4}-\d{2}-\d{2}$' THEN to_char((j->>'issueDate')::date,'DD.MM.YYYY')
         WHEN NULLIF(j->>'issueDate','') IS NOT NULL   THEN j->>'issueDate'
         ELSE NULL
       END,
    'DIREKTOR',              NULLIF(j->>'director',''),
    'ALOQA',                 NULLIF(j->>'verificationPhone','')
  ))::text AS qrcode_data_preview
FROM src
ORDER BY created_at;


-- ===== 2. MIGRATSIYA (INSERT) =====
-- Idempotent: qayta ishga tushsa dublikat qilmaydi.
--   - shu qr_code_id allaqachon bor bo'lsa -> o'tkazadi
--   - shu diplom allaqachon qr_codes ичida bor bo'lsa -> o'tkazadi
WITH src AS (
  SELECT p.id, p.created_at, p.qr_text::jsonb AS j
  FROM process p
  WHERE p.qr_text LIKE '{%'
),
built AS (
  SELECT DISTINCT ON ((extract(epoch FROM created_at) * 1000)::bigint)
    (extract(epoch FROM created_at) * 1000)::bigint AS qr_code_id,
    j->>'diplomaNumber' AS diplom,
    jsonb_strip_nulls(jsonb_build_object(
      'F.I.SH',                NULLIF(j->>'fullName',''),
      'PASPORT MA''LUMOTLARI', NULLIF(j->>'passport',''),
      'SERTIFIKAT RAQAMI',     NULLIF(j->>'certificateNumber',''),
      'QAYD RAQAMI',           NULLIF(j->>'registrationNumber',''),
      'DIPLOM RAQAMI',         NULLIF(j->>'diplomaNumber',''),
      'YO''NALISH NOMI',       NULLIF(j->>'organizationName',''),
      'MUDDATI',
         CASE
           WHEN j->>'validFrom' ~ '^\d{4}-\d{2}-\d{2}$' AND j->>'validTo' ~ '^\d{4}-\d{2}-\d{2}$'
             THEN to_char((j->>'validFrom')::date,'DD.MM.YYYY')||'-'||to_char((j->>'validTo')::date,'DD.MM.YYYY')
           WHEN NULLIF(j->>'validFrom','') IS NOT NULL AND NULLIF(j->>'validTo','') IS NOT NULL
             THEN (j->>'validFrom')||'-'||(j->>'validTo')
           ELSE NULL
         END,
      'AMAL QILISH MUDDATI',   NULLIF(j->>'durationYears',''),
      'MALAKA OSHIRISH SOATI', NULLIF(j->>'hours',''),
      'BERILGAN SANA',
         CASE
           WHEN j->>'issueDate' ~ '^\d{4}-\d{2}-\d{2}$' THEN to_char((j->>'issueDate')::date,'DD.MM.YYYY')
           WHEN NULLIF(j->>'issueDate','') IS NOT NULL   THEN j->>'issueDate'
           ELSE NULL
         END,
      'DIREKTOR',              NULLIF(j->>'director',''),
      'ALOQA',                 NULLIF(j->>'verificationPhone','')
    )) AS qrcode_data
  FROM src
  ORDER BY (extract(epoch FROM created_at) * 1000)::bigint, created_at
)
INSERT INTO qr_codes (qr_code_id, qrcode_data, is_active)
SELECT b.qr_code_id, b.qrcode_data, true
FROM built b
WHERE b.diplom IS NOT NULL AND b.diplom <> ''
  AND NOT EXISTS (SELECT 1 FROM qr_codes q WHERE q.qr_code_id = b.qr_code_id)
  AND NOT EXISTS (SELECT 1 FROM qr_codes q WHERE q.qrcode_data::text LIKE '%' || b.diplom || '%');
