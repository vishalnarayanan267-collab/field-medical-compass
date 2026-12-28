import { useEffect, useState } from "react";
import { Card, CardContent, CardHeader, CardTitle } from "@/components/ui/card";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import { Textarea } from "@/components/ui/textarea";
import { Select, SelectContent, SelectItem, SelectTrigger, SelectValue } from "@/components/ui/select";
import { Table, TableBody, TableCell, TableHead, TableHeader, TableRow } from "@/components/ui/table";
import { db } from "@/lib/db";
import { toast } from "sonner";
import { format, startOfWeek } from "date-fns";

type Staff = { id: string; staff_name: string; role: string; is_active: boolean };
type Plan = {
  id: string; worker_id: string; week_start: string;
  goal_notes: string; route_plan: string | null;
  worker?: { staff_name: string } | null;
};

// UI label -> stored DB role. 'field_rep' maps to the existing 'worker' role
// so every RLS policy keeps working unchanged.
const ROLE_OPTIONS = [
  { value: "worker", label: "Field Rep" },
  { value: "accountant", label: "Accountant" },
  { value: "admin", label: "Admin" },
] as const;

export function StaffManagement() {
  const [staff, setStaff] = useState<Staff[]>([]);
  const [plans, setPlans] = useState<Plan[]>([]);
  const [savingId, setSavingId] = useState<string | null>(null);

  const [pWorker, setPWorker] = useState("");
  const [pWeek, setPWeek] = useState(format(startOfWeek(new Date(), { weekStartsOn: 1 }), "yyyy-MM-dd"));
  const [pGoal, setPGoal] = useState("");
  const [pRoute, setPRoute] = useState("");
  const [savingPlan, setSavingPlan] = useState(false);

  async function load() {
    const [s, p] = await Promise.all([
      db.from("staff_profiles").select("id,staff_name,role,is_active").order("staff_name"),
      db.from("weekly_plans")
        .select("id,worker_id,week_start,goal_notes,route_plan,worker:staff_profiles!weekly_plans_worker_id_fkey(staff_name)")
        .order("week_start", { ascending: false }),
    ]);
    if (s.error) toast.error(s.error.message);
    setStaff((s.data as Staff[]) ?? []);
    setPlans((p.data as unknown as Plan[]) ?? []);
  }
  useEffect(() => { load(); }, []);

  async function setActive(id: string, is_active: boolean) {
    setSavingId(id);
    const { error } = await db.from("staff_profiles").update({ is_active }).eq("id", id);
    setSavingId(null);
    if (error) return toast.error(error.message);
    toast.success(is_active ? "Staff account activated" : "Staff account deactivated");
    load();
  }

  async function changeRole(id: string, role: string) {
    setSavingId(id);
    const { error } = await db.from("staff_profiles").update({ role }).eq("id", id);
    setSavingId(null);
    if (error) return toast.error(error.message);
    toast.success("Role updated");
    load();
  }

  async function savePlan() {
    if (!pWorker || !pGoal.trim()) return toast.error("Pick a worker and enter the weekly goal");
    const { data: u } = await db.auth.getUser();
    setSavingPlan(true);
    const { error } = await db.from("weekly_plans").upsert({
      worker_id: pWorker,
      week_start: pWeek,
      goal_notes: pGoal.trim(),
      route_plan: pRoute.trim() || null,
      created_by: u.user?.id ?? null,
    }, { onConflict: "worker_id,week_start" });
    setSavingPlan(false);
    if (error) return toast.error(error.message);
    toast.success("Weekly plan saved");
    setPGoal(""); setPRoute("");
    load();
  }

  return (
    <div className="space-y-4 px-3 sm:px-0">
      <Card className="border-2 border-slate-900/10 rounded-none shadow-none">
        <CardHeader className="border-b-2 border-slate-900/10">
          <CardTitle className="text-xl font-bold">Staff & Roles</CardTitle>
          <p className="text-xs text-slate-500">Manage roles and activate new staff accounts here. New sign-ups remain inactive until approved by an admin.</p>
        </CardHeader>
        <CardContent className="p-0 overflow-x-auto">
          <Table>
            <TableHeader>
              <TableRow className="bg-slate-900 hover:bg-slate-900">
                <TableHead className="text-white font-bold">Staff Member</TableHead>
                <TableHead className="text-white font-bold w-40">Role</TableHead>
                <TableHead className="text-white font-bold w-36">Account</TableHead>
              </TableRow>
            </TableHeader>
            <TableBody>
              {staff.length === 0 ? (
                <TableRow><TableCell colSpan={3} className="text-center py-6 text-slate-500">No staff yet</TableCell></TableRow>
              ) : staff.map((s) => (
                <TableRow key={s.id} className="border-b border-slate-900/10">
                  <TableCell className="font-semibold">{s.staff_name}</TableCell>
                  <TableCell>
                    <Select value={s.role} onValueChange={(v) => changeRole(s.id, v)} disabled={savingId === s.id}>
                      <SelectTrigger className="border-2 h-10"><SelectValue /></SelectTrigger>
                      <SelectContent className="z-[80]">
                        {ROLE_OPTIONS.map((r) => <SelectItem key={r.value} value={r.value}>{r.label}</SelectItem>)}
                      </SelectContent>
                    </Select>
                  </TableCell>
                  <TableCell>
                    <Button size="sm" variant={s.is_active ? "outline" : "default"} disabled={savingId === s.id} onClick={() => setActive(s.id, !s.is_active)}>
                      {s.is_active ? "Deactivate" : "Activate"}
                    </Button>
                  </TableCell>
                </TableRow>
              ))}
            </TableBody>
          </Table>
        </CardContent>
      </Card>

      <Card className="border-2 border-slate-900/10 rounded-none shadow-none">
        <CardHeader className="border-b-2 border-slate-900/10">
          <CardTitle className="text-xl font-bold">Weekly Plan & Route</CardTitle>
          <p className="text-xs text-slate-500">Set the weekly goal for a field rep. They see it in their "Weekly Plan" panel.</p>
        </CardHeader>
        <CardContent className="pt-4 space-y-3">
          <div className="grid gap-3 sm:grid-cols-2">
            <div className="space-y-2">
              <Label className="font-semibold">Worker</Label>
              <Select value={pWorker} onValueChange={setPWorker}>
                <SelectTrigger className="border-2"><SelectValue placeholder="Select worker" /></SelectTrigger>
                <SelectContent className="z-[80]">
                  {staff.filter((s) => s.role !== "admin").map((s) => (
                    <SelectItem key={s.id} value={s.id}>{s.staff_name}</SelectItem>
                  ))}
                </SelectContent>
              </Select>
            </div>
            <div className="space-y-2">
              <Label className="font-semibold">Week starting (Mon)</Label>
              <Input type="date" className="border-2" value={pWeek} onChange={(e) => setPWeek(e.target.value)} />
            </div>
          </div>
          <div className="space-y-2">
            <Label className="font-semibold">Weekly Goal</Label>
            <Textarea rows={3} className="border-2" value={pGoal} onChange={(e) => setPGoal(e.target.value)} placeholder="e.g. Close 3 pending orders in Madurai South" />
          </div>
          <div className="space-y-2">
            <Label className="font-semibold">Route Plan (optional)</Label>
            <Textarea rows={2} className="border-2" value={pRoute} onChange={(e) => setPRoute(e.target.value)} placeholder="Mon: Goripalayam · Tue: Anna Nagar · Wed: Theni" />
          </div>
          <Button onClick={savePlan} disabled={savingPlan} className="w-full h-12 font-bold rounded-none bg-slate-900 hover:bg-slate-800">
            {savingPlan ? "Saving…" : "Save Weekly Plan"}
          </Button>

          <div className="space-y-2 pt-2">
            <h3 className="text-xs font-bold uppercase tracking-widest text-slate-500">Recent Plans</h3>
            {plans.length === 0 ? (
              <p className="text-center text-sm text-slate-500 py-4 border-2 border-dashed border-slate-900/10">No plans yet</p>
            ) : plans.slice(0, 8).map((p) => (
              <div key={p.id} className="border-2 border-slate-900/10 p-3 text-sm">
                <div className="flex justify-between">
                  <span className="font-black">{p.worker?.staff_name ?? "—"}</span>
                  <span className="text-[10px] font-bold uppercase tracking-widest text-slate-600">Week of {p.week_start}</span>
                </div>
                <p className="mt-1 text-slate-700">{p.goal_notes}</p>
                {p.route_plan && <p className="mt-1 text-xs text-slate-500">Route: {p.route_plan}</p>}
              </div>
            ))}
          </div>
        </CardContent>
      </Card>
    </div>
  );
}
