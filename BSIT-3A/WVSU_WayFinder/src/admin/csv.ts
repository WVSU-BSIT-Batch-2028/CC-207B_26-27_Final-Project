export function csvCell(value: unknown): string {
 const text = value == null ? "" : typeof value === "object" ? JSON.stringify(value) : String(value);
 const safe = /^[\s]*[=+@-]/.test(text) ? "'" + text : text;
 return `"${safe.replaceAll('"','""')}"`;
}
export function exportCsv(name: string, rows: Record<string, unknown>[]) {
 if (!rows.length) return;
 const keys = [...new Set(rows.flatMap(row => Object.keys(row)))];
 const csv = [keys.map(csvCell).join(","), ...rows.map(row => keys.map(k => csvCell(row[k])).join(","))].join("\r\n");
 const url = URL.createObjectURL(new Blob(["\ufeff",csv],{type:"text/csv;charset=utf-8"}));
 const anchor=document.createElement("a"); anchor.href=url; anchor.download=name; anchor.click();
 setTimeout(()=>URL.revokeObjectURL(url),1000);
}
