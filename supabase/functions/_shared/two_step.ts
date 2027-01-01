// Two-step sign-in (1 Jan 2027, supabase/two_step.sql): true when this member turned it on and the session only gave the password.
// Call it with a token the auth server has just accepted (getUser), so reading the level out of it is safe.
// deno-lint-ignore no-explicit-any
export function owesCode(user: any, jwt: string): boolean {
  const on = ((user && user.factors) || []).some((f: { status?: string }) => f && f.status === "verified");
  if (!on) return false;
  try {
    const p = jwt.split(".")[1].replace(/-/g, "+").replace(/_/g, "/");
    return JSON.parse(atob(p)).aal !== "aal2";
  } catch { return true; }
}
