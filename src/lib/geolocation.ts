// Foreground geolocation capture. Silently no-ops if the browser blocks it,
// the user denies permission, or the device can't get a fix (basement, no GPS).
// It NEVER throws and NEVER blocks a form submission or task completion.

import { supabase } from "@/integrations/supabase/client";

export type Coords = { latitude: number; longitude: number; accuracy?: number };

export function captureCoords(timeoutMs = 8000): Promise<Coords | null> {
  return new Promise((resolve) => {
    let done = false;
    const finish = (v: Coords | null) => { if (!done) { done = true; resolve(v); } };

    // Hard ceiling — resolves null even if the browser never calls back.
    const timer = setTimeout(() => finish(null), timeoutMs + 500);

    try {
      if (typeof navigator === "undefined" || !navigator.geolocation) {
        clearTimeout(timer);
        return finish(null);
      }
      navigator.geolocation.getCurrentPosition(
        (pos) => {
          clearTimeout(timer);
          finish({
            latitude: Number(pos.coords.latitude.toFixed(6)),
            longitude: Number(pos.coords.longitude.toFixed(6)),
            accuracy: pos.coords.accuracy,
          });
        },
        (err) => {
          clearTimeout(timer);
          console.warn("[geolocation] unavailable — logging without coordinates:", err?.message ?? err);
          finish(null);
        },
        { enableHighAccuracy: true, timeout: timeoutMs, maximumAge: 60_000 },
      );
    } catch (e) {
      clearTimeout(timer);
      console.warn("[geolocation] capture threw — logging without coordinates:", e);
      finish(null);
    }
  });
}

/** Best-effort ledger write. Failures are swallowed so the caller's flow continues. */
export async function logStaffLocation(params: {
  staffId: string;
  coords: Coords | null;
  source: "visit_log" | "task_update" | "manual";
  relatedId?: string | null;
}): Promise<void> {
  if (!params.coords) return;
  try {
    const { error } = await supabase.from("staff_locations").insert({
      staff_id: params.staffId,
      latitude: params.coords.latitude,
      longitude: params.coords.longitude,
      accuracy: params.coords.accuracy ?? null,
      source: params.source,
      related_id: params.relatedId ?? null,
    });
    if (error) console.warn("[geolocation] ledger write failed:", error.message);
  } catch (e) {
    console.warn("[geolocation] ledger write threw:", e);
  }
}
