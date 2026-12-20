import { StrictMode } from "react";
import { createRoot } from "react-dom/client";
import { HashRouter } from "react-router-dom";
import App from "./CampusPreview";
import "./wf/app.css";
import "./wf/shell.css";
import "./wf/web.css";

createRoot(document.getElementById("root")!).render(
  <StrictMode>
    <HashRouter>
      <aside className="campus-preview-label">Local campus preview · blueprint and sketch review</aside>
      <App />
    </HashRouter>
  </StrictMode>,
);
