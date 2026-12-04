export interface Official {
  id: string;
  name: string;
  cred: string | null;
  role: string;
  unit: string;
  phone: string | null;
  tel: string | null;
}

export async function fetchOfficials(
  signal?: AbortSignal
): Promise<Official[]> {
  const url = import.meta.env.VITE_SUPABASE_URL?.replace(/\/$/, "");
  const key = import.meta.env.VITE_SUPABASE_ANON_KEY;

  if (!url || !key) {
    throw new Error("Supabase is not configured.");
  }

  const response = await fetch(
    `${url}/rest/v1/people?select=id,name,cred,role,unit,phone,tel&order=name.asc`,
    {
      headers: {
        apikey: key,
        Authorization: `Bearer ${key}`,
      },
      cache: "no-store",
      signal,
    }
  );

  if (!response.ok) {
    throw new Error("Unable to load university officials.");
  }

  return response.json();
}