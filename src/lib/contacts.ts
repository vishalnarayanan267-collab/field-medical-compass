export const SALUTATIONS = ["Dr.", "Mr.", "Mrs.", "Ms."] as const;

export const DESIGNATIONS = [
  "Doctor",
  "Technician",
  "Chief Technician",
  "OT In-Charge",
  "Pharmacist",
  "Purchase Manager",
  "Admin/Other",
] as const;

export const PURCHASE_STATUSES = [
  "Active Buyer",
  "Pending Order",
  "Follow-up Required",
  "Inactive",
] as const;

export const PRODUCT_CATEGORIES = [
  "Surgical Disposables",
  "Implants",
  "OT Equipment",
  "Diagnostics",
  "Pharma",
  "Other",
] as const;

/** Full display string: "Dr. Ramesh (Chief Technician)" */
export function formatContact(c: {
  salutation?: string | null;
  contact_name: string;
  posting_designation?: string | null;
}): string {
  const sal = c.salutation ? `${c.salutation} ` : "";
  const desig = c.posting_designation ? ` (${c.posting_designation})` : "";
  return `${sal}${c.contact_name}${desig}`;
}
