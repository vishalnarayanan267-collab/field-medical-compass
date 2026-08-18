import { useEffect, useState } from "react";
import { Card, CardContent, CardHeader, CardTitle } from "@/components/ui/card";
import { db } from "@/lib/db";
import { format, startOfWeek, addWeeks } from "date-fns";

type Plan = { id: string; week_start: string; goal_notes: string; route_plan: string | null };

export function WeeklyPlanPanel({ uid }: { uid: string }) {
  const [plans, setPlans] = useState<Plan[]>([]);

  useEffect(() => {
    if (!uid) return;
    const thisWeek = format(startOfWeek(new Date(), { weekStartsOn: 1 }), "yyyy-MM-dd");
    const nextWeek = format(addWeeks(startOfWeek(new Date(), { weekStartsOn: 1 }), 1), "yyyy-MM-dd");
    (async () => {
      const { data } = await db
        .from("weekly_plans")
        .select("id,week_start,goal_notes,route_plan")
        .eq("worker_id", uid)
        .in("week_start", [thisWeek, nextWeek])
        .order("week_start");
      setPlans((data as Plan[]) ?? []);
    })();
  }, [uid]);

  return (
    <Card className="border-2 border-slate-900/10 rounded-none shadow-none">
      <CardHeader className="border-b-2 border-slate-900/10">
        <CardTitle className="text-lg font-bold tracking-tight">Weekly Plan & Notes</CardTitle>
      </CardHeader>
      <CardContent className="pt-4 space-y-3">
        {plans.length === 0 ? (
          <p className="text-sm text-slate-500">No weekly plan assigned yet.</p>
        ) : plans.map((p) => (
          <div key={p.id} className="border-2 border-slate-900/10 p-3">
            <p className="text-[10px] font-black uppercase tracking-widest text-slate-600">Week of {p.week_start}</p>
            <p className="mt-1 text-sm font-semibold text-slate-900">{p.goal_notes}</p>
            {p.route_plan && <p className="mt-1 text-xs text-slate-600">Route: {p.route_plan}</p>}
          </div>
        ))}
      </CardContent>
    </Card>
  );
}
