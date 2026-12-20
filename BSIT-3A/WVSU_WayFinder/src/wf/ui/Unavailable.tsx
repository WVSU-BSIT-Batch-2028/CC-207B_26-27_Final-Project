import { Link } from "react-router-dom";
import { Bar } from "./chrome";

export function Unavailable({ title, message, back = "/home" }: { title: string; message: string; back?: string }) {
  return <section className="view">
    <Bar title={title} back={back} />
    <div className="scroll" style={{ top: 60 }}>
      <div className="pad stack gap-16">
        <h1 className="h1">{title}</h1>
        <p className="body" role="status">{message}</p>
        <Link className="btn outline" to={back}>Continue to WayFinder</Link>
      </div>
    </div>
  </section>;
}
