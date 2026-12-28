import { useEffect, useMemo, useState } from "react";
import { Card, CardContent, CardHeader, CardTitle } from "@/components/ui/card";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import { Button } from "@/components/ui/button";
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from "@/components/ui/select";
import { Table, TableBody, TableCell, TableHead, TableHeader, TableRow } from "@/components/ui/table";
import { Dialog, DialogContent, DialogHeader, DialogTitle, DialogFooter } from "@/components/ui/dialog";
import { db } from "@/lib/db";
import { supabase } from "@/integrations/supabase/client";
import { AddHospitalDialog } from "./AddHospitalDialog";
import { AddContactDialog } from "./AddContactDialog";
import { Pencil, Trash2 } from "lucide-react";
import { toast } from "sonner";
import { SALUTATIONS, DESIGNATIONS, PURCHASE_STATUSES, PRODUCT_CATEGORIES, formatContact } from "@/lib/contacts";

type Hospital = {
  id: string; h_name: string; branch_area: string; city: string;
  purchase_status: string | null; product_category: string | null;
};
type Contact = {
  id: string; h_id: string; salutation: string | null;
  contact_name: string; posting_designation: string; phone_number: string | null;
};

const ALL = "__all__";

export function DirectoryTab() {
  const [hospitals, setHospitals] = useState<Hospital[]>([]);
  const [contacts, setContacts] = useState<Contact[]>([]);
  const [canManage, setCanManage] = useState(false);
  const [selHospital, setSelHospital] = useState<string>("");

  const [statusFilter, setStatusFilter] = useState<string>(ALL);
  const [categoryFilter, setCategoryFilter] = useState<string>(ALL);
  const [search, setSearch] = useState("");

  const [editH, setEditH] = useState<Hospital | null>(null);
  const [editC, setEditC] = useState<Contact | null>(null);

  async function loadHospitals() {
    const { data, error } = await db.from("h_master").select("*").order("h_name");
    if (error) return toast.error(error.message);
    setHospitals((data as Hospital[]) ?? []);
  }
  async function loadContacts(hid: string) {
    if (!hid) return setContacts([]);
    const { data, error } = await db.from("h_contacts").select("*").eq("h_id", hid).order("contact_name");
    if (error) return toast.error(error.message);
    setContacts((data as Contact[]) ?? []);
  }

  useEffect(() => { loadHospitals(); }, []);
  useEffect(() => {
    let active = true;
    async function loadPermissions() {
      const { data: auth } = await supabase.auth.getUser();
      if (!auth.user) return;
      const { data: profile } = await supabase.from("staff_profiles").select("role").eq("id", auth.user.id).maybeSingle();
      if (active) setCanManage(profile?.role === "admin");
    }
    void loadPermissions();
    return () => { active = false; };
  }, []);
  useEffect(() => { loadContacts(selHospital); }, [selHospital]);

  const visibleHospitals = useMemo(() => {
    const s = search.trim().toLowerCase();
    return hospitals.filter((h) =>
      (statusFilter === ALL || (h.purchase_status ?? "Follow-up Required") === statusFilter) &&
      (categoryFilter === ALL || h.product_category === categoryFilter) &&
      (!s || `${h.h_name} ${h.branch_area} ${h.city}`.toLowerCase().includes(s))
    );
  }, [hospitals, statusFilter, categoryFilter, search]);

  async function delHospital(id: string) {
    if (!confirm("Delete this hospital? This will also delete its contacts and block deletion if visit logs exist.")) return;
    const { error } = await db.from("h_master").delete().eq("id", id);
    if (error) return toast.error(error.message);
    toast.success("Hospital deleted");
    if (selHospital === id) setSelHospital("");
    loadHospitals();
  }
  async function delContact(id: string) {
    if (!confirm("Delete this contact?")) return;
    const { error } = await db.from("h_contacts").delete().eq("id", id);
    if (error) return toast.error(error.message);
    toast.success("Contact deleted");
    loadContacts(selHospital);
  }

  async function saveHospital() {
    if (!editH) return;
    const { error } = await db.from("h_master").update({
      h_name: editH.h_name, branch_area: editH.branch_area, city: editH.city,
      purchase_status: editH.purchase_status ?? "Follow-up Required",
      product_category: editH.product_category || null,
    }).eq("id", editH.id);
    if (error) return toast.error(error.message);
    toast.success("Hospital updated");
    setEditH(null);
    loadHospitals();
  }
  async function saveContact() {
    if (!editC) return;
    const { error } = await db.from("h_contacts").update({
      salutation: editC.salutation ?? "Dr.",
      contact_name: editC.contact_name,
      posting_designation: editC.posting_designation,
      phone_number: editC.phone_number || null,
    }).eq("id", editC.id);
    if (error) return toast.error(error.message);
    toast.success("Contact updated");
    setEditC(null);
    loadContacts(selHospital);
  }

  const statusBadge = (s: string | null) => {
    const v = s ?? "Follow-up Required";
    const tone =
      v === "Active Buyer" ? "bg-emerald-600" :
      v === "Pending Order" ? "bg-amber-600" :
      v === "Inactive" ? "bg-slate-400" : "bg-slate-900";
    return <span className={`text-[10px] font-bold uppercase tracking-wider px-2 py-0.5 text-white ${tone}`}>{v}</span>;
  };

  return (
    <div className="space-y-4 px-3 sm:px-0">
      <Card className="border-2 border-slate-900/10 rounded-none shadow-none">
        <CardHeader className="border-b-2 border-slate-900/10 flex flex-row items-center justify-between">
          <CardTitle className="text-xl font-bold">Hospitals Directory</CardTitle>
          <AddHospitalDialog onCreated={() => loadHospitals()} />
        </CardHeader>

        <div className="grid gap-2 sm:grid-cols-3 p-3 border-b-2 border-slate-900/10 bg-slate-50">
          <Input className="border-2 h-11" placeholder="Search hospital / area / city…" value={search} onChange={(e) => setSearch(e.target.value)} />
          <Select value={statusFilter} onValueChange={setStatusFilter}>
            <SelectTrigger className="border-2 h-11"><SelectValue placeholder="Purchase status" /></SelectTrigger>
            <SelectContent className="z-[80]">
              <SelectItem value={ALL}>All purchase statuses</SelectItem>
              {PURCHASE_STATUSES.map((s) => <SelectItem key={s} value={s}>{s}</SelectItem>)}
            </SelectContent>
          </Select>
          <Select value={categoryFilter} onValueChange={setCategoryFilter}>
            <SelectTrigger className="border-2 h-11"><SelectValue placeholder="Product category" /></SelectTrigger>
            <SelectContent className="z-[80]">
              <SelectItem value={ALL}>All product categories</SelectItem>
              {PRODUCT_CATEGORIES.map((c) => <SelectItem key={c} value={c}>{c}</SelectItem>)}
            </SelectContent>
          </Select>
        </div>

        <CardContent className="p-0">
          <div className="overflow-x-auto">
            <Table>
              <TableHeader>
                <TableRow className="bg-slate-900 hover:bg-slate-900">
                  <TableHead className="text-white font-bold">Hospital</TableHead>
                  <TableHead className="text-white font-bold">Branch</TableHead>
                  <TableHead className="text-white font-bold">City</TableHead>
                  <TableHead className="text-white font-bold">Purchase Status</TableHead>
                  <TableHead className="text-white font-bold">Category</TableHead>
                  <TableHead className="text-white font-bold text-right">Actions</TableHead>
                </TableRow>
              </TableHeader>
              <TableBody>
                {visibleHospitals.length === 0 ? (
                  <TableRow><TableCell colSpan={6} className="text-center py-6 text-slate-500">No hospitals match these filters</TableCell></TableRow>
                ) : visibleHospitals.map((h) => (
                  <TableRow
                    key={h.id}
                    onClick={() => setSelHospital(h.id)}
                    className={`border-b border-slate-900/10 cursor-pointer ${selHospital === h.id ? "bg-slate-100" : ""}`}
                  >
                    <TableCell className="font-semibold">{h.h_name}</TableCell>
                    <TableCell>{h.branch_area}</TableCell>
                    <TableCell>{h.city}</TableCell>
                    <TableCell>{statusBadge(h.purchase_status)}</TableCell>
                    <TableCell className="text-xs">{h.product_category ?? "—"}</TableCell>
                    <TableCell className="text-right whitespace-nowrap">
                      {canManage && <>
                        <Button size="icon" variant="ghost" onClick={(e) => { e.stopPropagation(); setEditH(h); }} aria-label="Edit hospital">
                          <Pencil className="h-4 w-4" />
                        </Button>
                        <Button size="icon" variant="ghost" onClick={(e) => { e.stopPropagation(); delHospital(h.id); }} aria-label="Delete hospital">
                          <Trash2 className="h-4 w-4 text-red-600" />
                        </Button>
                      </>}
                    </TableCell>
                  </TableRow>
                ))}
              </TableBody>
            </Table>
          </div>
        </CardContent>
      </Card>

      <Card className="border-2 border-slate-900/10 rounded-none shadow-none">
        <CardHeader className="border-b-2 border-slate-900/10 flex flex-row items-center justify-between">
          <div>
            <CardTitle className="text-xl font-bold">Contacts Directory</CardTitle>
            <p className="text-xs text-slate-500 mt-1">
              {selHospital ? `Showing contacts for ${hospitals.find(h => h.id === selHospital)?.h_name}` : "Click a hospital above to view its contacts"}
            </p>
          </div>
          <AddContactDialog hospitalId={selHospital || null} onCreated={() => loadContacts(selHospital)} />
        </CardHeader>
        <CardContent className="p-0">
          <div className="overflow-x-auto">
            <Table>
              <TableHeader>
                <TableRow className="bg-slate-900 hover:bg-slate-900">
                  <TableHead className="text-white font-bold">Contact</TableHead>
                  <TableHead className="text-white font-bold">Designation</TableHead>
                  <TableHead className="text-white font-bold">Phone</TableHead>
                  <TableHead className="text-white font-bold text-right">Actions</TableHead>
                </TableRow>
              </TableHeader>
              <TableBody>
                {!selHospital ? (
                  <TableRow><TableCell colSpan={4} className="text-center py-6 text-slate-500">Pick a hospital</TableCell></TableRow>
                ) : contacts.length === 0 ? (
                  <TableRow><TableCell colSpan={4} className="text-center py-6 text-slate-500">No contacts yet</TableCell></TableRow>
                ) : contacts.map((c) => (
                  <TableRow key={c.id} className="border-b border-slate-900/10">
                    <TableCell className="font-semibold">{formatContact(c)}</TableCell>
                    <TableCell>{c.posting_designation}</TableCell>
                    <TableCell>{c.phone_number ?? "—"}</TableCell>
                    <TableCell className="text-right whitespace-nowrap">
                      {canManage && <>
                        <Button size="icon" variant="ghost" onClick={() => setEditC(c)} aria-label="Edit contact">
                          <Pencil className="h-4 w-4" />
                        </Button>
                        <Button size="icon" variant="ghost" onClick={() => delContact(c.id)} aria-label="Delete contact">
                          <Trash2 className="h-4 w-4 text-red-600" />
                        </Button>
                      </>}
                    </TableCell>
                  </TableRow>
                ))}
              </TableBody>
            </Table>
          </div>
        </CardContent>
      </Card>

      <Dialog open={!!editH} onOpenChange={(o) => !o && setEditH(null)}>
        <DialogContent>
          <DialogHeader><DialogTitle>Edit Hospital</DialogTitle></DialogHeader>
          {editH && (
            <div className="space-y-3">
              <div><Label>Name</Label><Input className="border-2" value={editH.h_name} onChange={(e) => setEditH({ ...editH, h_name: e.target.value })} /></div>
              <div><Label>Branch / Area</Label><Input className="border-2" value={editH.branch_area} onChange={(e) => setEditH({ ...editH, branch_area: e.target.value })} /></div>
              <div><Label>City</Label><Input className="border-2" value={editH.city} onChange={(e) => setEditH({ ...editH, city: e.target.value })} /></div>
              <div>
                <Label>Purchase Status</Label>
                <Select value={editH.purchase_status ?? "Follow-up Required"} onValueChange={(v) => setEditH({ ...editH, purchase_status: v })}>
                  <SelectTrigger className="border-2"><SelectValue /></SelectTrigger>
                  <SelectContent className="z-[80]">
                    {PURCHASE_STATUSES.map((s) => <SelectItem key={s} value={s}>{s}</SelectItem>)}
                  </SelectContent>
                </Select>
              </div>
              <div>
                <Label>Product Category</Label>
                <Select value={editH.product_category ?? ""} onValueChange={(v) => setEditH({ ...editH, product_category: v })}>
                  <SelectTrigger className="border-2"><SelectValue placeholder="—" /></SelectTrigger>
                  <SelectContent className="z-[80]">
                    {PRODUCT_CATEGORIES.map((c) => <SelectItem key={c} value={c}>{c}</SelectItem>)}
                  </SelectContent>
                </Select>
              </div>
            </div>
          )}
          <DialogFooter><Button onClick={saveHospital}>Save</Button></DialogFooter>
        </DialogContent>
      </Dialog>

      <Dialog open={!!editC} onOpenChange={(o) => !o && setEditC(null)}>
        <DialogContent>
          <DialogHeader><DialogTitle>Edit Contact</DialogTitle></DialogHeader>
          {editC && (
            <div className="space-y-3">
              <div className="grid grid-cols-[110px_1fr] gap-2">
                <div>
                  <Label>Salutation</Label>
                  <Select value={editC.salutation ?? "Dr."} onValueChange={(v) => setEditC({ ...editC, salutation: v })}>
                    <SelectTrigger className="border-2"><SelectValue /></SelectTrigger>
                    <SelectContent className="z-[80]">
                      {SALUTATIONS.map((s) => <SelectItem key={s} value={s}>{s}</SelectItem>)}
                    </SelectContent>
                  </Select>
                </div>
                <div>
                  <Label>Name</Label>
                  <Input className="border-2" value={editC.contact_name} onChange={(e) => setEditC({ ...editC, contact_name: e.target.value })} />
                </div>
              </div>
              <div>
                <Label>Designation</Label>
                <Select value={editC.posting_designation} onValueChange={(v) => setEditC({ ...editC, posting_designation: v })}>
                  <SelectTrigger className="border-2"><SelectValue placeholder="Select designation" /></SelectTrigger>
                  <SelectContent className="z-[80]">
                    {DESIGNATIONS.map((d) => <SelectItem key={d} value={d}>{d}</SelectItem>)}
                    {!DESIGNATIONS.includes(editC.posting_designation as typeof DESIGNATIONS[number]) && editC.posting_designation && (
                      <SelectItem value={editC.posting_designation}>{editC.posting_designation} (current)</SelectItem>
                    )}
                  </SelectContent>
                </Select>
              </div>
              <div><Label>Phone</Label><Input className="border-2" value={editC.phone_number ?? ""} onChange={(e) => setEditC({ ...editC, phone_number: e.target.value })} /></div>
              <p className="text-xs font-semibold text-slate-600">Displays as: {formatContact(editC)}</p>
            </div>
          )}
          <DialogFooter><Button onClick={saveContact}>Save</Button></DialogFooter>
        </DialogContent>
      </Dialog>
    </div>
  );
}
