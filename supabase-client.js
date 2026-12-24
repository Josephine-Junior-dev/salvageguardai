// Supabase browser client for SalvageGuard AI.
// Uses the same Garage Operations project and its public publishable key.
import { createClient } from "https://cdn.jsdelivr.net/npm/@supabase/supabase-js@2/+esm";
const cfg = window.SALVAGEGUARD_SUPABASE;
if (!cfg?.url || !cfg?.anonKey) throw new Error("SalvageGuard Supabase configuration is missing.");
export const salvageSupabase = createClient(cfg.url, cfg.anonKey, {
  auth: { persistSession: true, autoRefreshToken: true, detectSessionInUrl: true }
});
