import { useState } from "react";
import { Dialog, DialogContent, DialogHeader, DialogTitle, DialogTrigger, DialogFooter } from "@/components/ui/dialog";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from "@/components/ui/select";
import { Plus } from "lucide-react";
import { db } from "@/lib/db";
import { toast } from "sonner";
import { PURCHASE_STATUSES, PRODUCT_CATEGORIES } from "@/lib/contacts";

export function AddHospitalDialog({ onCreated }: { onCreated: (id: string) => void }) {
  const [open, setOpen] = useState(false);
  const [h_name, setName] = useState("");
  const [branch_area, setBranch] = useState("");
  const [city, setCity] = useState("");
  const [purchase_status, setStatus] = useState<string>("Follow-up Required");
  const [product_category, setCategory] = useState<string>("");
  const [saving, setSaving] = useState(false);

  async function submit() {
    if (!h_name || !branch_area || !city) return toast.error("Fill all fields");
    setSaving(true);
    const { data, error } = await db
      .from("h_master")
      .insert({ h_name, branch_area, city, purchase_status, product_category: product_category || null })
      .select("id")
      .single();
    setSaving(false);
    if (error) return toast.error(error.message);
    toast.success("Hospital added");
    onCreated(data.id);
    setOpen(false);
    setName(""); setBranch(""); setCity(""); setStatus("Follow-up Required"); setCategory("");
  }

  return (
    <Dialog open={open} onOpenChange={setOpen}>
      <DialogTrigger asChild>
        <Button type="button" size="icon" variant="outline" className="shrink-0 border-2">
          <Plus className="h-4 w-4" />
        </Button>
      </DialogTrigger>
      <DialogContent>
        <DialogHeader><DialogTitle>Add Hospital Branch</DialogTitle></DialogHeader>
        <div className="space-y-3">
          <div><Label>Hospital Name</Label><Input className="border-2" value={h_name} onChange={(e) => setName(e.target.value)} /></div>
          <div><Label>Branch / Area</Label><Input className="border-2" value={branch_area} onChange={(e) => setBranch(e.target.value)} /></div>
          <div><Label>City</Label><Input className="border-2" value={city} onChange={(e) => setCity(e.target.value)} /></div>
          <div>
            <Label>Purchase Status</Label>
            <Select value={purchase_status} onValueChange={setStatus}>
              <SelectTrigger className="border-2"><SelectValue /></SelectTrigger>
              <SelectContent className="z-[80]">
                {PURCHASE_STATUSES.map((s) => <SelectItem key={s} value={s}>{s}</SelectItem>)}
              </SelectContent>
            </Select>
          </div>
          <div>
            <Label>Product Category (optional)</Label>
            <Select value={product_category} onValueChange={setCategory}>
              <SelectTrigger className="border-2"><SelectValue placeholder="—" /></SelectTrigger>
              <SelectContent className="z-[80]">
                {PRODUCT_CATEGORIES.map((c) => <SelectItem key={c} value={c}>{c}</SelectItem>)}
              </SelectContent>
            </Select>
          </div>
        </div>
        <DialogFooter><Button onClick={submit} disabled={saving}>{saving ? "Saving…" : "Save Hospital"}</Button></DialogFooter>
      </DialogContent>
    </Dialog>
  );
}
