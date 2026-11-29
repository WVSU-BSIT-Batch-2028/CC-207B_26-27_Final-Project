import { useState } from "react";
import { Link, useParams, useSearchParams } from "react-router-dom";
import { getFaculty, searchFaculty } from "../../lib/data";
import type { Faculty } from "../../lib/types";
import { useAsync } from "../../lib/usePlaces";
import { I, W, enc, useWF } from "../core";
import { BUNDLED_ROOMS } from "../data/roomDirectory";
import { Bar, Tabs } from "../ui/chrome";

function FacultyLoadError({ retry }: { retry: () => void }) {
  return <div className="card stack gap-12"><p role="alert">Couldn’t load faculty records.</p>
    <button className="btn outline" type="button" onClick={retry}>Retry</button></div>;
}

export function FacultyList({ query }: { query: string }) {
  const result = useAsync(query, () => searchFaculty(query));
  if (result.state === "error") return <FacultyLoadError retry={result.reload} />;
  if (result.state !== "done") return <p role="status">Loading faculty…</p>;
  const { data, mode } = result.result;
  return <>
    {mode === "demo" && <p className="small">Sample faculty records</p>}
    {data.length ? <div className="list">{data.map((faculty) => (
      <Link key={faculty.id} className="item office-row" to={`/directory/faculty/${enc(faculty.id)}${query ? `?q=${enc(query)}` : ""}`}>
        <span className="grow"><span className="h3">{faculty.fullName}</span>
          <span className="small">{[faculty.positionTitle || faculty.department, faculty.collegeUnit || faculty.collegeCode].filter(Boolean).join(" · ")}</span></span>
        <I n="chev" cls="ico chev" />
      </Link>
    ))}</div> : <p>No faculty records found.</p>}
  </>;
}

function FacultyDetails({ faculty }: { faculty: Faculty }) {
  const [copyResult, setCopyResult] = useState("");
  const { office, officialEmail } = faculty;
  const parentId = office?.parent?.id;
  const room = parentId ? BUNDLED_ROOMS.find((r) => r.id === office?.id && r.b === parentId) : undefined;
  const building = parentId ? Object.entries(W.places).find(([, p]: [string, any]) => p.dbId === parentId && p.shape)?.[0] : undefined;

  async function copyEmail(email: string) {
    try {
      await navigator.clipboard.writeText(email);
      setCopyResult("Email copied.");
    } catch {
      setCopyResult("Couldn’t copy the email address.");
    }
  }

  return <div className="card stack gap-12">
    {faculty.isDemo && <p className="small">Sample faculty record</p>}
    <h1 className="h1">{faculty.fullName}</h1>
    {faculty.positionTitle && <p>{faculty.positionTitle}</p>}
    {faculty.department && <p>{faculty.department}</p>}
    {(faculty.collegeUnit || faculty.collegeCode) && <p>{faculty.collegeUnit || faculty.collegeCode}</p>}
    {officialEmail && <div className="stack gap-8">
      <h2 className="h3">Official email</h2>
      <a className="link" style={{ overflowWrap: "anywhere" }} href={`mailto:${encodeURIComponent(officialEmail).replace("%40", "@")}`}>{officialEmail}</a>
      <button className="btn sm outline" type="button" onClick={() => void copyEmail(officialEmail)}>Copy email</button>
      {copyResult && <p className="small" role="status">{copyResult}</p>}
    </div>}
    {faculty.officeHours && <div><h2 className="h3">Service hours</h2><p>{faculty.officeHours}</p></div>}
    {office ? <div><h2 className="h3">Office</h2><p>{[office.name, office.parent?.name, office.floor == null ? null : `Floor ${office.floor}`].filter(Boolean).join(" · ")}</p></div>
      : <p className="small">Office location unconfirmed.</p>}
    {room?.app ? <Link className="btn primary" to={`/map/place/${room.app}?room=${enc(room.id)}`}><I n="map" /> Show office on map</Link>
      : building && <Link className="btn outline" to={`/map/place/${building}`}><I n="map" /> Show building on map</Link>}
  </div>;
}

function Profile({ id }: { id: string }) {
  const result = useAsync(id, () => getFaculty(id));
  if (result.state === "error") return <FacultyLoadError retry={result.reload} />;
  if (result.state !== "done") return <p role="status">Loading faculty profile…</p>;
  return result.result.data ? <FacultyDetails faculty={result.result.data} /> : <p>Faculty profile unavailable.</p>;
}

export function FacultyProfile() {
  const { id = "" } = useParams();
  const [params] = useSearchParams();
  const query = params.get("q");
  const { S } = useWF();
  return <section className={`view${S.signed ? " has-tabs" : ""}`}>
    <Bar title="Faculty profile" back={`/directory?tab=faculty${query ? `&q=${enc(query)}` : ""}`} backLabel="Faculty" />
    <div className="scroll" style={{ top: 60 }}><div className="pad"><Profile key={id} id={id} /></div></div>
    {S.signed && <Tabs on="Directory" />}
  </section>;
}
