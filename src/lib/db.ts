// Loosely-typed Supabase client alias.
// Used for tables/columns added in the latest migration whose generated types
// have not been regenerated yet. Behaves identically at runtime.
import type { SupabaseClient } from "@supabase/supabase-js";
import { supabase } from "@/integrations/supabase/client";

// eslint-disable-next-line @typescript-eslint/no-explicit-any
export const db = supabase as unknown as SupabaseClient<any, "public", any>;
