import { useEffect, useState } from "react";
import { Card, CardContent, CardHeader, CardTitle } from "@/components/ui/card";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import { Textarea } from "@/components/ui/textarea";
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from "@/components/ui/select";
import { supabase } from "@/integrations/supabase/client";
import { db } from "@/lib/db";
import { formatContact } from "@/lib/contacts";
import { toast } from "sonner";
import { Package } from "lucide-react";
import { differenceInCalendarDays, format, parseISO } from "date-fns";

export const KIT_STATUSES = ["Checked Out", "Pending Follow-up", "Returned"] as const;

type Kit = {
  id: string; kit_name: string; serial_number: string | null; checked_out_date: string; due_date: string;
  status: string; notes: string | null;
  h_master: { h_name: string; branch_area: string; city: string } | null;
  contact: { salutation: string | null; contact_name: string; posting_designation: string } | null;
  staff: { staff_name: string } | null;
};
type H = { id: string; h_name: string; branch_area: string; city: string };
type C = { id: string; salutation: string | null; contact_name: string; posting_designation: string };

export function DemoKitsPanel({ admin = false }: { admin?: boolean }) {
  const [kits, setKits] = useState<Kit[]>([]);
  const [filter, setFilter] = useState<string>("open");
  const [hospitals, setHospitals] = useState<H[]>([]);
  const [contacts, setContacts] = useState<C[]>([]);
  const [hId, setHId] = useState(""); const [cId, setCId] = useState("");
  const [name, setName] = useState(""); const [serial, setSerial] = useState("");
  const [due, setDue] = useState(format(new Date(Date.now() + 7 * 864e5), "yyyy-MM-dd"));
  const [notes, setNotes] = useState(""); const [saving, setSaving] = useState(false);

  async function load() {
    let q = db.from("demo_kits")
      .select("id,kit_name,serial_number,checked_out_date,due_date,status,notes,h_master(h_name,branch_area,city),contact:h_contacts(salutation,contact_name,posting_designation),staff:staff_profiles!demo_kits_staff_id_fkey(staff_name)")
      .order("due_date");
    if (filter === "open") q = q.neq("status", "Returned");
    else if (filter !== "all") q = q.eq("status", filter);
    const { data, error } = await q;
    if (error) return toast.error(error.message);
    setKits((data as unknown as Kit[]) ?? []);
  }
  useEffect(() => { load(); }, [filter]);
  useEffect(() => {
    if (admin) return;
    supabase.from("h_master").select("id,h_name,branch_area,city").order("h_name").then(({ data }) => setHospitals(data ?? []));
  }, [admin]);
  useEffect(() => {
    setCId("");
    if (!hId) return setContacts([]);
    db.from("h_contacts").select("id,salutation,contact_name,posting_designation").eq("h_id", hId).order("contact_name")
      .then(({ data }) => setContacts((data as C[]) ?? []));
  }, [hId]);

  async function checkout() {
    if (!name.trim() || !hId || !due) return toast.error("Kit name, hospital & due date required");
    const { data: u } = await supabase.auth.getUser();
    if (!u.user) return toast.error("Not signed in");
    setSaving(true);
    const { error } = await db.from("demo_kits").insert({
      kit_name: name.trim(), serial_number: serial.trim() || null, staff_id: u.user.id,
      h_id: hId, contact_id: cId || null, due_date: due, notes: notes.trim() || null,
    });
    setSaving(false);
    if (error) return toast.error(error.message);
    toast.success("Kit checked out");
    setName(""); setSerial(""); setNotes(""); setCId("");
    load();
  }

  async function setStatus(k: Kit, status: string) {
    const { error } = await db.from("demo_kits").update({ status, returned_at: status === "Returned" ? new Date().toISOString() : null }).eq("id", k.id);
    if (error) return toast.error(error.message);
    toast.success(`Marked ${status}`); load();
  }
ort { useEffect, useState } from "react";
import { Card, CardContent, CardHeader, CardTitle } from "@/components/ui/card";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import { Textarea } from "@/components/ui/textarea";
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from "@/components/ui/select";
import { supabase } from "@/integrations/supabase/client";
import { db } from "@/lib/db";
import { formatContact } from "@/lib/contacts";
import { toast } from "sonner";
import { Package } from "lucide-react";
import { differenceInCalendarDays, format, parseISO } from "date-fns";

export const KIT_STATUSES = ["Checked Out", "Pending Follow-up", "Returned"] as const;

type Kit = {
  id: string; kit_name: string; serial_number: string | null; checked_out_date: string; due_date: string;
  status: string; notes: string | null;
  h_master: { h_name: string; branch_area: string; city: string } | null;
  contact: { salutation: string | null; contact_name: string; posting_designation: string } | null;
  staff: { staff_name: string } | null;
};
type H = { id: string; h_name: string; branch_area: string; city: string };
type C = { id: string; salutation: string | null; contact_name: string; posting_designation: string };

export function DemoKitsPanel({ admin = false }: { admin?: boolean }) {
  const [kits, setKits] = useState<Kit[]>([]);
  const [filter, setFilter] = useState<string>("open");
  const [hospitals, setHospitals] = useState<H[]>([]);
  const [contacts, setContacts] = useState<C[]>([]);
  const [hId, setHId] = useState(""); const [cId, setCId] = useState("");
  const [name, setName] = useState(""); const [serial, setSerial] = useState("");
  const [due, setDue] = useState(format(new Date(Date.now() + 7 * 864e5), "yyyy-MM-dd"));
  const [notes, setNotes] = useState(""); const [saving, setSaving] = useState(false);

  async function load() {
    let q = db.from("demo_kits")
      .select("id,kit_name,serial_number,checked_out_date,due_date,status,notes,h_master(h_name,branch_area,city),contact:h_contacts(salutation,contact_name,posting_designation),staff:staff_profiles!demo_kits_staff_id_fkey(staff_name)")
      .order("due_date");
    if (filter === "open") q = q.neq("status", "Returned");
    else if (filter !== "all") q = q.eq("status", filter);
    const { data, error } = await q;
    if (error) return toast.error(error.message);
    setKits((data as unknown as Kit[]) ?? []);
  }
  useEffect(() => { load(); }, [filter]);
  useEffect(() => {
    if (admin) return;
    supabase.from("h_master").select("id,h_name,branch_area,city").order("h_name").then(({ data }) => setHospitals(data ?? []));
  }, [admin]);
  useEffect(() => {
    setCId("");
    if (!hId) return setContacts([]);
    db.from("h_contacts").select("id,salutation,contact_name,posting_designation").eq("h_id", hId).order("contact_name")
      .then(({ data }) => setContacts((data as C[]) ?? []));
  }, [hId]);

  async function checkout() {
    if (!name.trim() || !hId || !due) return toast.error("Kit name, hospital & due date required");
    const { data: u } = await supabase.auth.getUser();
    if (!u.user) return toast.error("Not signed in");
    setSaving(true);
    const { error } = await db.from("demo_kits").insert({
      kit_name: name.trim(), serial_number: serial.trim() || null, staff_id: u.user.id,
      h_id: hId, contact_id: cId || null, due_date: due, notes: notes.trim() || null,
    });
    setSaving(false);
    if (error) return toast.error(error.message);
    toast.success("Kit checked out");
    setName(""); setSerial(""); setNotes(""); setCId("");
    load();
  }

  async function setStatus(k: Kit, status: string) {
    const { error } = await db.from("demo_kits").update({ status, returned_at: status === "Returned" ? new Date().toISOString() : null }).eq("id", k.id);
    if (error) return toast.error(error.message);
    toast.success(`Marked ${status}`); load();
  }
  async function remove(k: Kit) {
    if (!confirm(`Delete record for "${k.kit_name}"?`)) return;
    const { error } = await db.from("demo_kits").delete().eq("id", k.id);
    if (error) return toast.error(error.message);
    load();
  }

  return (
    <div className="space-y-3 px-3 sm:px-0">
      {!admin && (
        <Card className="border-2 border-slate-900/10 rounded-none shadow-none">
          <CardHeader className="border-b-2 border-slate-900/10">
            <CardTitle className="text-xl font-bold tracking-tight flex items-center gap-2"><Package className="h-5 w-5" />Hand Over Sample / Demo Kit</CardTitle>
          </CardHeader>
          <CardContent className="pt-4 space-y-3">
            <div className="grid grid-cols-1 sm:grid-cols-2 gap-3">
              <div><Label className="font-semibold">Kit / Device Name</Label><Input className="border-2 h-11" value={name} onChange={(e) => setName(e.target.value)} placeholder="e.g. Laparoscopic trial kit" /></div>
              <div><Label className="font-semibold">Serial / Batch No.</Label><Input className="border-2 h-11" value={serial} onChange={(e) => setSerial(e.target.value)} placeholder="Optional" /></div>
              <div><Label className="font-semibold">Hospital</Label>
                <Select value={hId} onValueChange={setHId}><SelectTrigger className="border-2 h-11"><SelectValue placeholder="Select hospital" /></SelectTrigger>
                  <SelectContent>{hospitals.map((h) => <SelectItem key={h.id} value={h.id}>{h.h_name} — {h.branch_area}, {h.city}</SelectItem>)}</SelectContent></Select></div>
              <div><Label className="font-semibold">Handed To</Label>
                <Select value={cId} onValueChange={setCId} disabled={!hId}><SelectTrigger className="border-2 h-11"><SelectValue placeholder={hId ? "Select contact" : "Pick hospital first"} /></SelectTrigger>
                  <SelectContent>{contacts.map((c) => <SelectItem key={c.id} value={c.id}>{formatContact(c)}</SelectItem>)}</SelectContent></Select></div>
              <div><Label className="font-semibold">Return / Follow-up Due</Label><Input type="date" className="border-2 h-11" value={due} onChange={(e) => setDue(e.target.value)} /></div>
            </div>
            <div><Label className="font-semibold">Notes</Label><Textarea rows={2} className="border-2" value={notes} onChange={(e) => setNotes(e.target.value)} /></div>
            <Button onClick={checkout} disabled={saving} className="w-full h-12 font-bold rounded-none bg-slate-900 hover:bg-slate-800">{saving ? "Saving…" : "Check Out Kit"}</Button>
          </CardContent>
        </Card>
      )}

      <Card className="border-2 border-slate-900/10 rounded-none shadow-none">
        <CardHeader className="border-b-2 border-slate-900/10 flex flex-row items-center justify-between gap-2">
          <CardTitle className="text-xl font-bold tracking-tight">{admin ? "Sample Inventory — All Reps" : "My Kits in the Field"}</CardTitle>
          <Select value={filter} onValueChange={setFilter}>
            <SelectTrigger className="border-2 w-40 h-10"><SelectValue /></SelectTrigger>
            <SelectContent>
              <SelectItem value="open">Open (not returned)</SelectItem>
              {KIT_STATUSES.map((s) => <SelectItem key={s} value={s}>{s}</SelectItem>)}
              <SelectItem value="all">All</SelectItem>
            </SelectContent>
          </Select>
        </CardHeader>
        <CardContent className="pt-4 space-y-2">
          {kits.length === 0 ? <p className="text-center text-sm text-slate-500 py-4">No kits</p> : kits.map((k) => {
            const d = differenceInCalendarDays(parseISO(k.due_date), new Date());
            const overdue = k.status !== "Returned" && d < 0;
            const tone = k.status === "Returned" ? "bg-emerald-600 text-white" : k.status === "Pending Follow-up" ? "bg-amber-500 text-slate-900" : "bg-slate-900 text-white";
            return (
              <div key={k.id} className={`border-2 p-3 space-y-2 ${overdue ? "border-red-600" : "border-slate-900/20"}`}>
                <div className="flex flex-wrap items-center gap-2">
                  <span className={`text-[10px] font-black uppercase tracking-wider px-2 py-0.5 ${tone}`}>{k.status}</span>
                  {overdue && <span className="text-[10px] font-black uppercase tracking-wider px-2 py-0.5 bg-red-600 text-white">Overdue {-d}d</span>}
                  <span className="font-bold">{k.kit_name}</span>
                  {k.serial_number && <span className="text-xs text-slate-500">#{k.serial_number}</span>}
                </div>
                <div className="text-sm">{k.h_master?.h_name} <span className="text-slate-600">— {k.h_master?.branch_area}, {k.h_master?.city}</span></div>
                {k.contact && <div className="text-xs text-slate-600">Handed to: {formatContact(k.contact)}</div>}
                <div className="text-xs text-slate-600">Out: {k.checked_out_date} · Due: <b>{k.due_date}</b>{admin && <> · Rep: <b>{k.staff?.staff_name}</b></>}</div>
                {k.notes && <div className="text-xs text-slate-700">{k.notes}</div>}
                <div className="flex gap-2">
                  <Select value={k.status} onValueChange={(v) => setStatus(k, v)}>
                    <SelectTrigger className="border-2 h-10 flex-1"><SelectValue /></SelectTrigger>
                    <SelectContent>{KIT_STATUSES.map((s) => <SelectItem key={s} value={s}>{s}</SelectItem>)}</SelectContent>
                  </Select>

                </div>
              </div>
            );
          })}
        </CardContent>
      </Card>
    </div>
  );
}
