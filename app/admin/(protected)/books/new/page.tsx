import type { Metadata } from "next";
import { BookForm } from "@/components/admin/book-form";
import { createBookAction } from "@/app/admin/(protected)/books/actions";
import { getAdminCategories } from "@/lib/books";
import { assertAuthorized } from "@/lib/security/guards";
import { createAdminSupabaseClient } from "@/lib/supabase/server";

export const metadata: Metadata = { title: "Add Book" };
export const dynamic = "force-dynamic";

async function getNextBookNumber(): Promise<string> {
  const client = createAdminSupabaseClient();
  const { data, error } = await client.rpc("get_next_uh_book_code");
  if (!error && typeof data === "string" && /^UH-BOOK-[1-9]\d*$/.test(data)) {
    return data;
  }

  let maximum = 0;
  const pageSize = 1000;
  for (let offset = 0; ; offset += pageSize) {
    const { data: rows, error: rowsError } = await client
      .from("books")
      .select("book_number")
      .range(offset, offset + pageSize - 1);
    if (rowsError) break;
    for (const row of rows ?? []) {
      const match = row.book_number?.trim().toUpperCase().match(/^UH-BOOK-(\d+)$/);
      if (match) maximum = Math.max(maximum, Number(match[1]));
    }
    if (!rows || rows.length < pageSize) break;
  }
  return `UH-BOOK-${maximum + 1}`;
}

export default async function AddBookPage() {
  await assertAuthorized("admin");
  const categories = await getAdminCategories();
  const nextBookNumber = await getNextBookNumber();
  const defaultValues = {
    isbn: nextBookNumber,
    subcategory: nextBookNumber,
    edition: nextBookNumber,
    tags: nextBookNumber,
    publicationYear: "1111",
  };

  return (
    <main className="admin-page">
      <header className="admin-page-header"><div><p className="eyebrow">Catalogue</p><h1 className="display-font">Add Book</h1></div></header>
      <BookForm action={createBookAction} categories={categories} defaultBookNumber={nextBookNumber} defaultValues={defaultValues} mode="create" />
    </main>
  );
}
