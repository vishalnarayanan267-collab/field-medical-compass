import { useState } from "react";
import { Dialog, DialogContent, DialogHeader, DialogTitle, DialogTrigger, DialogFooter } from "@/components/ui/dialog";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from "@/components/ui/select";
import { Plus } from "lucide-react";
import { db } from "@/lib/db";
import { toast } from "sonner";
import { SALUTATIONS, DESIGNATIONS, formatContact } from "@/lib/contacts";

export function AddContactDialog({ hospitalId, onCreated }: { hospitalId: string | null; onCreated: (id: string) => void }) {
  const [open, setOpen] = useState(false);
  const [salutation, setSalutation] = useState<string>("Dr.");
  const [contact_name, setName] = useState("");
  const [posting_designation, setDesig] = useState<string>("");
  const [phone_number, setPhone] = useState("");
  const [saving, setSaving] = useState(false);

  async function submit() {
    if (!hospitalId) return toast.error("Pick a hospital first");
    if (!contact_name.trim() || !posting_designation) return toast.error("Name & designation required");
    setSaving(true);
    const { data, error } = await db
      .from("h_contacts")
      .insert({ h_id: hospitalId, salutation, contact_name: contact_name.trim(), posting_designation, phone_number: phone_number || null })
      .select("id")
      .single();
    setSaving(false);
    if (error) return toast.error(error.message);
    toast.success("Contact added");
    onCreated(data.id);
    setOpen(false);
    setSalutation("Dr."); setName(""); setDesig(""); setPhone("");
  }

  return (
    <Dialog open={open} onOpenChange={setOpen}>
      <DialogTrigger asChild>
        <Button type="button" size="icon" variant="outline" disabled={!hospitalId} className="shrink-0 border-2">
          <Plus className="h-4 w-4" />
        </Button>
      </DialogTrigger>
      <DialogContent>
        <DialogHeader><DialogTitle>Add Contact</DialogTitle></DialogHeader>
        <div className="space-y-3">
          <div className="grid grid-cols-[110px_1fr] gap-2">
            <div>
              <Label>Salutation</Label>
              <Select value={salutation} onValueChange={setSalutation}>
                <SelectTrigger className="border-2"><SelectValue /></SelectTrigger>
                <SelectContent className="z-[80]">
                  {SALUTATIONS.map((s) => <SelectItem key={s} value={s}>{s}</SelectItem>)}
                </SelectContent>
              </Select>
            </div>
            <div>
              <Label>Name</Label>
              <Input className="border-2" value={contact_name} onChange={(e) => setName(e.target.value)} placeholder="Ramesh Kumar" />
            </div>
          </div>
          <div>
            <Label>Designation</Label>
            <Select value={posting_designation} onValueChange={setDesig}>
              <SelectTrigger className="border-2"><SelectValue placeholder="Select designation" /></SelectTrigger>
              <SelectContent className="z-[80]">
                {DESIGNATIONS.map((d) => <SelectItem key={d} value={d}>{d}</SelectItem>)}
              </SelectContent>
            </Select>
          </div>
          <div><Label>Phone (optional)</Label><Input className="border-2" value={phone_number} onChange={(e) => setPhone(e.target.value)} /></div>
          {contact_name.trim() && (
            <p className="text-xs font-semibold text-slate-600">
              Saves as: {formatContact({ salutation, contact_name: contact_name.trim(), posting_designation })}
            </p>
          )}
        </div>
        <DialogFooter><Button onClick={submit} disabled={saving}>{saving ? "Saving…" : "Save Contact"}</Button></DialogFooter>
      </DialogContent>
    </Dialog>
  );
}
