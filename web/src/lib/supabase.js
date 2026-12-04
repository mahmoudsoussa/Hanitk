import { createClient } from '@supabase/supabase-js';
import { SUPABASE_URL, SUPABASE_PUBLISHABLE_KEY } from '../config.js';

// RLS is the actual authorization layer. The browser never holds a secret/service role key.
export const db = createClient(SUPABASE_URL, SUPABASE_PUBLISHABLE_KEY, {
  auth: { persistSession: true, autoRefreshToken: true, detectSessionInUrl: true, flowType: 'pkce' }
});

export async function checked(promise) {
  const { data, error } = await promise;
  if (error) throw error;
  return data;
}

export async function call(name, parameters = {}) {
  return checked(db.rpc(name, parameters));
}
