/** Lets the IDE type-check Edge Functions when the Deno extension is off (no runtime effect). */
declare const Deno: {
  env: { get(key: string): string | undefined };
  serve(handler: (req: Request) => Response | Promise<Response>): void;
};