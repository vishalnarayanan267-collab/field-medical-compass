import { useEffect, useState } from "react";
import { Card, CardContent, CardHeader, CardTitle } from "@/components/ui/card";
import { Button } from "@/components/ui/button";
import { db } from "@/lib/db";
import { toast } from "sonner";
import { formatContact } from "@/lib/contacts";
import { AlarmClock, Check } from "lucide-react";
import { differenceInCalendarDays, parseISO } from "date-fns";

export const ACTION_TYPES = ["Quotation Review", "Sample Collection", "Price Negotiation", "Demo Scheduling", "Payment Follow-up", "Other"] as const;

type FU = {
  id: string; action_type: string; due_date: string; notes: string | null; status: string;
  h_master: { h_name: string; branch_area: string; city: string } | null;
  contact: { salutation: string | null; contact_name: string; posting_designation: string } | null;
  staff: { staff_name: string } | null;
};

export function FollowUpsFeed({ admin = false, refreshKey = 0 }: { admin?: boolean; refreshKey?: number }) {
  const [rows, setRows] = useState<FU[]>([]);
  const [showDone, setShowDone] = useState(false);

  async function load() {
    let q = db.from("follow_ups")
      .select("id,action_type,due_date,notes,status,h_master(h_name,branch_area,city),contact:h_contacts(salutation,contact_name,posting_designation),staff:staff_profiles!follow_ups_staff_id_fkey(staff_name)")
      .order("due_date", { ascending: true });
    if (!showDone) q = q.eq("status", "Pending");
    const { data, error } = await q;
    if (error) return toast.error(error.message);
    setRows((data as unknown as FU[]) ?? []);
  }
  useEffect(() => { load(); }, [showDone, refreshKey]);

  async function toggle(r: FU) {
    const done = r.status !== "Done";
    const { error } = await db.from("follow_ups").update({ status: done ? "Done" : "Pending", completed_at: done ? new Date().toISOString() : null }).eq("id", r.id);
    if (error) return toast.error(error.message);
    toast.success(done ? "Follow-up closed" : "Reopened");
    load();
  }

  return (
    <Card className="border-2 border-slate-900/10 rounded-none shadow-none">
      <CardHeader className="border-b-2 border-slate-900/10 flex flex-row items-center justify-between gap-2">
        <CardTitle className="text-xl font-bold tracking-tight flex items-center gap-2"><AlarmClock className="h-5 w-5" />Pending Follow-ups</CardTitle>
        <Button size="sm" variant="outline" className="rounded-none border-2 font-bold" onClick={() => setShowDone(!showDone)}>
          {showDone ? "Hide done" : "Show done"}
        </Button>
      </CardHeader>
      <CardContent className="pt-4 space-y-2">
        {rows.length === 0 ? <p className="text-center text-sm text-slate-500 py-4">Nothing pending — all touchpoints covered.</p> :
          rows.map((r) => {
            const d = differenceInCalendarDays(parseISO(r.due_date), new Date());
            const tone = r.status === "Done" ? "bg-slate-200 text-slate-700" : d < 0 ? "bg-red-600 text-white" : d === 0 ? "bg-amber-500 text-slate-900" : "bg-slate-900 text-white";
            const label = r.status === "Done" ? "Done" : d < 0 ? `Overdue ${-d}d` : d === 0 ? "Due today" : `In ${d}d`;
            return (
              <div key={r.id} className="border-2 border-slate-900/20 p-3 flex items-start gap-3">
                <div className="flex-1 min-w-0 space-y-1">
                  <div className="flex flex-wrap items-center gap-2">
                    <span className={`text-[10px] font-black uppercase tracking-wider px-2 py-0.5 ${tone}`}>{label}</span>
                    <span className="text-sm font-bold">{r.action_type}</span>
                    <span className="text-xs text-slate-500">{r.due_date}</span>
                  </div>
                  <div className="text-sm font-semibold truncate">{r.h_master?.h_name} <span className="font-normal text-slate-600">— {r.h_master?.branch_area}, {r.h_master?.city}</span></div>
                  {r.contact && <div className="text-xs text-slate-600">{formatContact(r.contact)}</div>}
                  {admin && <div className="text-xs text-slate-600">Rep: <b>{r.staff?.staff_name}</b></div>}
                  {r.notes && <div className="text-xs text-slate-700">{r.notes}</div>}
                </div>
                <Button size="sm" onClick={() => toggle(r)} className="rounded-none font-bold h-10 shrink-0" variant={r.status === "Done" ? "outline" : "default"}>
                  <Check className="h-4 w-4" />{r.status === "Done" ? "Reopen" : "Done"}
                </Button>
              </div>
            );
          })}
      </CardContent>
    </Card>
  );
}
