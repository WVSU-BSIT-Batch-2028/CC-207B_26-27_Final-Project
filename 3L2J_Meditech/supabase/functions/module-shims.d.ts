/** IDE-only typings; Supabase Edge resolves npm:@supabase/supabase-js@2 via deno.json at deploy. */
declare module "@supabase/supabase-js" {
  export function createClient(
    supabaseUrl: string,
    supabaseKey: string,
    options?: Record<string, unknown>,
  ): {
    auth: {
      getUser(): Promise<{
        data: { user: { id: string } | null };
        error: unknown;
      }>;
    };
    from(table: string): any;
    rpc(fn: string, params: Record<string, unknown>): Promise<unknown>;
  };
}