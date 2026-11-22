ALTER TABLE public.books
  ADD COLUMN IF NOT EXISTS book_number text;

UPDATE public.books
SET book_number = CASE
  WHEN upper(btrim(book_number)) ~ '^UH-BOOK-[0-9]+$'
    THEN 'UH-BOOK-' || greatest((regexp_replace(upper(btrim(book_number)), '^UH-BOOK-', ''))::numeric, 1)::text
  ELSE NULL
END
WHERE book_number IS NOT NULL;

WITH duplicate_serials AS (
  SELECT
    id,
    row_number() OVER (
      PARTITION BY upper(btrim(book_number))
      ORDER BY added_at ASC, id ASC
    ) AS duplicate_rank
  FROM public.books
  WHERE book_number IS NOT NULL
)
UPDATE public.books AS b
SET book_number = NULL
FROM duplicate_serials AS d
WHERE b.id = d.id
  AND d.duplicate_rank > 1;

ALTER TABLE public.books DROP CONSTRAINT IF EXISTS books_book_number_format_check;
ALTER TABLE public.books
  ADD CONSTRAINT books_book_number_format_check
  CHECK (book_number IS NULL OR book_number ~ '^UH-BOOK-[1-9][0-9]*$');

DROP INDEX IF EXISTS public.books_book_number_unique_idx;
CREATE UNIQUE INDEX IF NOT EXISTS books_book_number_normalized_unique_idx
  ON public.books (upper(btrim(book_number)))
  WHERE book_number IS NOT NULL;

CREATE OR REPLACE FUNCTION public.get_next_uh_book_code()
RETURNS text
LANGUAGE plpgsql
VOLATILE
SET search_path = public, pg_catalog
AS $$
DECLARE
  next_suffix numeric;
BEGIN
  PERFORM pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended('uh-book-serial', 0)
  );

  SELECT COALESCE(MAX(
    (
      regexp_replace(
        upper(btrim(book_number)),
        '^UH-BOOK-',
        ''
      )
    )::numeric
  ), 0) + 1
  INTO next_suffix
  FROM public.books
  WHERE upper(btrim(book_number)) ~ '^UH-BOOK-[0-9]+$';

  RETURN 'UH-BOOK-' || next_suffix::text;
END;
$$;

REVOKE ALL ON FUNCTION public.get_next_uh_book_code() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_next_uh_book_code() TO service_role;
