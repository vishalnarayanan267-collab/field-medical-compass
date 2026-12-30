import { createFileRoute, useNavigate } from "@tanstack/react-router";
import { useEffect, useState } from "react";
import { Toaster } from "@/components/ui/sonner";
import { WorkerDashboard } from "@/components/WorkerDashboard";
import { AdminDashboard } from "@/components/AdminDashboard";
import { BillingDashboard } from "@/components/BillingDashboard";
import { supabase } from "@/integrations/supabase/client";
import { Briefcase, Loader2, LogOut, ShieldCheck, User, Menu, LayoutDashboard, ClipboardPlus, ListTodo, Package, Contact, CalendarDays, FileBarChart, Map, Users, Receipt, CreditCard, CheckCheck } from "lucide-react";
import { Sheet, SheetContent, SheetHeader, SheetTitle, SheetTrigger } from "@/components/ui/sheet";
import { WorkerSection } from "@/components/WorkerDashboard";
import { Button } from "@/components/ui/button";

export const Route = createFileRoute("/")({
  component: Index,
  head: () => ({ meta: [
    { title: "Lifecare Portal — Field Workspace" }, { name: "description", content: "Manage hospital visits, payments and tasks in the Lifecare field workspace." },
    { property: "og:title", content: "Lifecare Portal — Field Workspace" }, { property: "og:description", content: "Manage hospital visits, payments and tasks in the Lifecare field workspace." },
    { property: "og:type", content: "website" }, { name: "twitter:card", content: "summary" },
  ] }),
});

type Role = "worker" | "field_rep" | "admin" | "accountant";
type ViewMode = "field" | "billing";

const VIEW_KEY = "lifecare_view_mode";

function Index() {
  const navigate = useNavigate();
  const [ready, setReady] = useState(false);
  const [role, setRole] = useState<Role | null>(null);
  const [name, setName] = useState<string>("");
  const [isActive, setIsActive] = useState<boolean | null>(null);
  const [profileError, setProfileError] = useState<string | null>(null);
  const [view, setView] = useState<ViewMode>("field");
  const [section, setSection] = useState<WorkerSection>("home");
  const [adminSection, setAdminSection] = useState("reports");
  const [billingSection, setBillingSection] = useState("invoices");
  const [menuOpen, setMenuOpen] = useState(false);

  useEffect(() => {
    let cancelled = false;
    async function load() {
      const { data } = await supabase.auth.getUser();
      if (!data.user) {
        navigate({ to: "/auth", replace: true });
        return;
      }
      const loadProfile = () => supabase
        .from("staff_profiles")
        .select("role,staff_name,is_active")
        .eq("id", data.user.id)
        .maybeSingle();

      let { data: profile, error: profileLoadError } = await loadProfile();

      // Only the two fixed, email-verified LifeCare admin identities can be
      // promoted by this server-checked RPC. All other sign-ups remain inactive.
      if (!profileLoadError && profile?.is_active !== true) {
        const { data: adminClaim } = await supabase.rpc("claim_lifecare_admin_access");
        if (adminClaim === true) {
          const refreshed = await loadProfile();
          profile = refreshed.data;
          profileLoadError = refreshed.error;
        }
      }

      if (cancelled) return;
      if (profileLoadError) {
        setProfileError("We could not verify your staff access. Please contact the LifeCare administrator.");
        setReady(true);
        return;
      }
      const r = (profile?.role as Role) ?? "worker";
      setRole(r);
      setName(profile?.staff_name ?? data.user.email ?? "");
      setIsActive(profile?.is_active ?? false);
      const saved = localStorage.getItem(VIEW_KEY) as ViewMode | null;
      setView(saved ?? (r === "accountant" ? "billing" : "field"));
      setReady(true);
    }
    load();
    const { data: sub } = supabase.auth.onAuthStateChange((event) => {
      if (event === "SIGNED_OUT") navigate({ to: "/auth", replace: true });
    });
    return () => { cancelled = true; sub.subscription.unsubscribe(); };
  }, [navigate]);

  function toggleView() {
    const next: ViewMode = view === "field" ? "billing" : "field";
    setView(next);
    setSection("home");
    localStorage.setItem(VIEW_KEY, next);
  }

  async function signOut() {
    await supabase.auth.signOut();
    navigate({ to: "/auth", replace: true });
  }

  if (!ready) {
    return (
      <div className="min-h-screen flex items-center justify-center text-slate-500">
        <Loader2 className="h-5 w-5 animate-spin mr-2" /> Loading…
      </div>
    );
  }

  if (profileError) {
    return (
      <div className="min-h-screen bg-slate-50 flex items-center justify-center px-4">
        <Toaster position="top-center" />
        <div className="w-full max-w-md border-2 border-red-200 bg-white p-6 space-y-4">
          <ShieldCheck className="h-8 w-8 text-red-600" />
          <h1 className="text-xl font-black">Access check unavailable</h1>
          <p className="text-sm text-slate-600">{profileError}</p>
          <Button onClick={signOut} className="w-full">Sign out</Button>
        </div>
      </div>
    );
  }

  const isBilling = view === "billing" && role !== "worker" && role !== "field_rep";
  const isAdmin = role === "admin";
  const fieldMenu = [
    { id: "kits", label: "Sample Kits", icon: Package }, { id: "directory", label: "Hospital Directory", icon: Contact }, { id: "leaves", label: "Time Off", icon: CalendarDays },
  ] as const;
  const adminMenu = [
    { id: "reports", label: "Reports", icon: FileBarChart }, { id: "followups", label: "Follow-ups", icon: ListTodo }, { id: "kits", label: "Sample Kits", icon: Package }, { id: "dispatch", label: "Dispatch", icon: CalendarDays }, { id: "locations", label: "Live Map", icon: Map }, { id: "directory", label: "Directory", icon: Contact }, { id: "leaves", label: "Leaves", icon: CalendarDays }, { id: "staff", label: "Staff Management", icon: Users },
  ] as const;
  const billingMenu = [
    { id: "invoices", label: "Invoices", icon: Receipt }, { id: "collections", label: "Collections", icon: CreditCard }, { id: "verify", label: "Verify Expenses", icon: CheckCheck },
  ] as const;
  if (isActive === false) {
    return (
      <div className="min-h-screen bg-slate-50 flex items-center justify-center px-4">
        <Toaster position="top-center" />
        <div className="w-full max-w-md border-2 border-slate-900/15 bg-white p-6 space-y-4">
          <ShieldCheck className="h-8 w-8 text-slate-700" />
          <h1 className="text-xl font-black">Account awaiting activation</h1>
          <p className="text-sm text-slate-600">Your account was created successfully, but a LifeCare administrator must activate it before you can access field or business records.</p>
          <p className="text-sm font-semibold">{name}</p>
          <Button onClick={signOut} className="w-full">Sign out</Button>
        </div>
      </div>
    );
  }

  const menuItems = isBilling ? billingMenu : isAdmin ? adminMenu : fieldMenu;

  return (
    <div className="min-h-screen bg-slate-50 text-slate-900">
      <Toaster position="top-center" />
      <header className="border-b-2 border-slate-900 bg-white sticky top-0 z-40">
        <div className="mx-auto max-w-6xl px-4 py-3 grid grid-cols-[minmax(0,1fr)_auto_auto] items-center gap-2 sm:gap-3">
          <div className="min-w-0 flex-1">
            <h1 className="text-xl sm:text-2xl font-black tracking-tight truncate">Lifecare Portal</h1>
            <p className="text-xs font-medium text-muted-foreground truncate">
              {role === "admin" ? <ShieldCheck className="h-3 w-3" /> : <User className="h-3 w-3" />}
              {role} · {name} · {isBilling ? "Billing Mode" : "Field Mode"}
            </p>
          </div>
          <Sheet open={menuOpen} onOpenChange={setMenuOpen}>
            <SheetTrigger asChild><Button variant="outline" size="icon" aria-label="Open menu" title="Open menu" className="h-11 w-11 shrink-0 border-2"><Menu className="h-5 w-5" /></Button></SheetTrigger>
            <SheetContent side="left" className="w-[min(86vw,340px)] overflow-y-auto">
              <SheetHeader className="mb-6 text-left"><SheetTitle className="text-xl">Lifecare Portal</SheetTitle></SheetHeader>
              <nav aria-label="Workspace" className="space-y-1">
                {!isBilling && !isAdmin && [
                  { id: "home", label: "Home Dashboard", icon: LayoutDashboard }, { id: "log", label: "Visit Log", icon: ClipboardPlus }, { id: "payment", label: "Record Payment", icon: CreditCard }, { id: "tasks", label: "My Tasks", icon: ListTodo },
                ].map((item) => <Button key={item.id} variant={section === item.id ? "secondary" : "ghost"} onClick={() => { setSection(item.id as WorkerSection); setMenuOpen(false); }} className="h-12 w-full justify-start gap-3 text-base"><item.icon className="h-5 w-5" />{item.label}</Button>)}
                {!isBilling && !isAdmin && <div className="my-3 border-t border-border" />}
                {menuItems.map((item) => <Button key={item.id} variant="ghost" onClick={() => { if (isBilling) setBillingSection(item.id); else if (isAdmin) setAdminSection(item.id); else setSection(item.id as WorkerSection); setMenuOpen(false); }} className="h-12 w-full justify-start gap-3 text-base"><item.icon className="h-5 w-5" />{item.label}</Button>)}
                <div className="my-3 border-t border-border" />
                {(isAdmin || role === "accountant") && <Button variant="ghost" onClick={() => { toggleView(); setMenuOpen(false); }} className="h-12 w-full justify-start gap-3 text-base"><Briefcase className="h-5 w-5" />{isBilling ? "Switch to Field" : "Switch to Billing & Accounts Panel"}</Button>}
              </nav>
            </SheetContent>
          </Sheet>
          <Button onClick={signOut} variant="outline" className="h-11 w-11 shrink-0 border-2 sm:w-auto" aria-label="Sign out" title="Sign out">
            <LogOut className="h-4 w-4 sm:mr-1.5" /><span className="hidden sm:inline">Sign Out</span>
          </Button>
        </div>
      </header>

      <main className="mx-auto max-w-6xl px-0 sm:px-4 py-4 sm:py-6">
        {isBilling
          ? <BillingDashboard section={billingSection} onSectionChange={setBillingSection} />
          : role === "admin"
            ? <AdminDashboard section={adminSection} onSectionChange={setAdminSection} />
            : <WorkerDashboard section={section} onSectionChange={setSection} />}
      </main>
    </div>
  );
}
