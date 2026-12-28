/**
 * Build spreadsheet-safe CSV output.
 *
 * Quoting/escaping prevents CSV structure injection. Prefixing untrusted
 * formula-leading text with an apostrophe prevents spreadsheet applications
 * from evaluating it as a formula when a human opens the export.
 */
export function buildCsv(
  headers: string[],
  rows: (string | number | null | undefined)[][],
): string {
  const escapeCell = (value: unknown): string => {
    let text = String(value ?? "").replace(/\r\n?/g, "\n").replace(/\n/g, " ");

    // Only string input is treated as untrusted spreadsheet text. Numeric
    // values remain numeric so legitimate negative numbers are not rewritten.
    if (
      typeof value === "string" &&
      /^[\u0000-\u0020]*[=+\-@]/.test(text)
    ) {
      text = "'" + text;
    }

    return `"${text.replace(/"/g, '""')}"`;
  };

  return (
    "\uFEFF" +
    [
      headers.map(escapeCell).join(","),
      ...rows.map((row) => row.map(escapeCell).join(",")),
    ].join("\r\n")
  );
}

/** Builds a UTF-8 BOM CSV string and triggers a browser download. */
export function downloadCsv(
  filename: string,
  headers: string[],
  rows: (string | number | null | undefined)[][],
): void {
  const csv = buildCsv(headers, rows);
  const blob = new Blob([csv], { type: "text/csv;charset=utf-8;" });
  const url = URL.createObjectURL(blob);
  const link = document.createElement("a");

  link.href = url;
  link.setAttribute("download", filename);
  document.body.appendChild(link);
  link.click();
  document.body.removeChild(link);

  window.setTimeout(() => URL.revokeObjectURL(url), 1000);
}
