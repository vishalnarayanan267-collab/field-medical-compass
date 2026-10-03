import { useEffect, useState } from "react";
import { toast } from "sonner";
import { CreditCard } from "lucide-react";
import { supabase } from "@/integrations/supabase/client";
import { Button } from "@/components/ui/button";
import { Card, CardContent, CardHeader, CardTitle } from "@/components/ui/card";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from "@/components/ui/select";

type Invoice = { id: string; invoice_number: string; amount: number; status: string; h_master: { h_name: string; branch_area: string } | null };
const METHODS = ["Cash", "Bank Transfer", "UPI", "Cheque", "Card", "Other"];
export function QuickPayment({ onDone }: { onDone: () => void }) {
  const [invoices, setInvoices] = useState<Invoice[]>([]);
  const [invoice, setInvoice] = useState("");
  const [amount, setAmount] = useState("");
  const [method, setMethod] = useState("Cash");
  const [reference, setReference] = useState("");
  const [saving, setSaving] = useState(false);
  useEffect(() => {
    supabase.from("invoices").select("id,invoice_number,amount,status,h_master(h_name,branch_area)").order("issued_date", { ascending: false }).then(({ data, error }) => {
      if (error) toast.error("Could not load invoices");
      else setInvoices((data as Invoice[] ?? []).filter((i) => i.status !== "Paid" && i.status !== "Cancelled"));
    });
  }, []);
  async function save() {
    if (!invoice || !Number.isFinite(Number(amount)) || Number(amount) <= 0) return toast.error("Choose an invoice and enter a valid amount");
    setSaving(true);
    try {
      const { data: auth, error: authError } = await supabase.auth.getUser();
      if (authError || !auth.user) return toast.error("Please sign in again");
      const { error } = await supabase.from("collections").insert({ invoice_id: invoice, amount: Number(amount), method, reference_note: reference.trim() || null, collected_by: auth.user.id });
      if (error) return toast.error(error.message);
      toast.success("Payment recorded");
      onDone();
    } catch { toast.error("Could not record payment. Please try again."); }
    finally { setSaving(false); }
  }
  return <Card className="rounded-md border-2 border-border shadow-none">
    <CardHeader className="border-b border-border"><CardTitle className="flex items-center gap-2 text-xl"><CreditCard className="h-5 w-5" />Record Payment</CardTitle></CardHeader>
    <CardContent className="space-y-5 pt-5">
      <div className="space-y-2"><Label>Invoice</Label><Select value={invoice} onValueChange={setInvoice}><SelectTrigger className="h-12 border-2"><SelectValue placeholder="Select an invoice" /></SelectTrigger><SelectContent>{invoices.map((i) => <SelectItem key={i.id} value={i.id}>{i.h_master?.h_name ?? "Hospital"} · {i.h_master?.branch_area} · {i.invoice_number}</SelectItem>)}</SelectContent></Select></div>
      <div className="space-y-2"><Label>Amount (₹)</Label><Input className="h-12 border-2" type="number" min="0.01" step="0.01" inputMode="decimal" value={amount} onChange={(e) => setAmount(e.target.value)} placeholder="0.00" /></div>
      <div className="space-y-2"><Label>Payment method</Label><Select value={method} onValueChange={setMethod}><SelectTrigger className="h-12 border-2"><SelectValue /></SelectTrigger><SelectContent>{METHODS.map((m) => <SelectItem key={m} value={m}>{m}</SelectItem>)}</SelectContent></Select></div>
      <div className="space-y-2"><Label>Reference (optional)</Label><Input className="h-12 border-2" value={reference} onChange={(e) => setReference(e.target.value)} /></div>
      <Button onClick={save} disabled={saving} className="h-12 w-full text-base font-semibold">{saving ? "Recording…" : "Record Payment"}</Button>
    </CardContent>
  </Card>;
}
