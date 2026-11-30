/* WVSU WayFinder: routes for the redesigned app (design source: ~/Downloads/WayFinder-SVGs). */
import { lazy, Suspense, useEffect, type ReactNode } from "react";
import { Navigate, Route, Routes, useLocation, useMatch, type Location } from "react-router-dom";
import { StoreProvider, useWF } from "./wf/core";
import { Intro, LiveAccount, Login, ProfileSetup, SigningIn, Welcome, WrongAccount } from "./wf/screens/Onboarding";
import { Home, Klass, Lock, Manual, Notifications, PushHost, Reading, Review, Scan, Schedule } from "./wf/screens/Schedule";
import { Blueprint, FloorView, MapHome, PinPicker, Place, RouteView, StartPicker, Stops } from "./wf/screens/Map";
import { AskSheet, Directory, DirectoryProcess, Office } from "./wf/screens/Directory";
import { FacultyProfile } from "./wf/screens/Faculty";
import { LiveAskSheet } from "./wf/live/AskSheet";
import type { AppMode } from "./config/mode";
import { appMode } from "./config/runtimeMode";
import { Unavailable } from "./wf/ui/Unavailable";

const AdminRoutes = lazy(() => import("./admin/AdminRoutes"));

/** Deep links into signed-in screens act signed in, like the prototype. */
function Signed({ children }: { children: ReactNode }) {
  const { S, set, demo } = useWF();
  useEffect(() => { if (demo && !S.signed) set((d) => { d.signed = true; }); }, [demo, S.signed, set]);
  return <>{children}</>;
}
function Root() {
  const { S, auth } = useWF();
  if (auth.pending) return <p role="status">Checking your sign-in…</p>;
  return <Navigate to={S.signed ? "/home" : "/welcome"} replace />;
}
function screenRoutes(demo: boolean) {
  const simulated = (screen: ReactNode, title: string, message: string, back?: string) =>
    demo ? screen : <Unavailable title={title} message={message} back={back} />;
  const signIn = (screen: ReactNode) => simulated(screen, "Student sign-in", "Student sign-in is not available yet.", "/login");
  const scan = (screen: ReactNode) => simulated(screen, "Timetable scanning", "Photo and PDF import are not available yet. You can add classes by hand.", "/manual");
  const notifications = (screen: ReactNode) => simulated(screen, "Notifications", "Class reminders are not available yet.");
  return (
    <>
      <Route path="/" element={<Root />} />
      <Route path="/welcome" element={<Welcome />} />
      <Route path="/intro" element={<Intro />} />
      <Route path="/login" element={<Login />} />
      <Route path="/google" element={demo ? <Login google /> : <Navigate to="/login" replace />} />
      <Route path="/signing-in" element={signIn(<SigningIn />)} />
      <Route path="/wrong-account" element={signIn(<WrongAccount />)} />
      <Route path="/profile" element={demo ? <Signed><ProfileSetup /></Signed> : <LiveAccount />} />
      <Route path="/home" element={<Signed><Home /></Signed>} />
      <Route path="/notifications" element={notifications(<Signed><Notifications /></Signed>)} />
      <Route path="/lock" element={notifications(<Signed><Lock /></Signed>)} />
      <Route path="/scan" element={scan(<Signed><Scan /></Signed>)} />
      <Route path="/scan/reading" element={scan(<Signed><Reading /></Signed>)} />
      <Route path="/scan/review" element={scan(<Signed><Review /></Signed>)} />
      <Route path="/manual" element={<Signed><Manual /></Signed>} />
      <Route path="/schedule" element={<Signed><Schedule /></Signed>} />
      <Route path="/class/:code/:mi" element={<Signed><Klass /></Signed>} />
      <Route path="/map" element={<MapHome />} />
      <Route path="/map/place/:id" element={<Place />} />
      <Route path="/map/floor/:id" element={<FloorView />} />
      <Route path="/map/blueprint/:id" element={<Blueprint />} />
      <Route path="/map/start" element={<StartPicker />} />
      <Route path="/map/pin" element={<PinPicker />} />
      <Route path="/map/route" element={<RouteView />} />
      <Route path="/map/stops" element={<Stops />} />
      <Route path="/directory" element={<Directory />} />
      <Route path="/directory/office/:id" element={<Office />} />
      <Route path="/directory/faculty/:id" element={<FacultyProfile />} />
      <Route path="/directory/process/:id" element={<DirectoryProcess />} />
    </>
  );
}
/** Ask WayFinder opens as a sheet over the screen you came from (rendered at the top level, not nested). */
function Screens() {
  const loc = useLocation();
  const { demo } = useWF();
  const ask = /^\/ask(\/answer)?\/?$/.exec(loc.pathname);
  const back = (loc.state as { back?: string } | null)?.back || "/home";
  const [pathname, search = ""] = back.split("?");
  const under: Location = { ...loc, pathname, search: search ? `?${search}` : "", state: null, key: "ask-under" };
  if (demo && ask) return <Signed><AskSheet answer={!!ask[1]}
    under={<Routes location={under}>{screenRoutes(demo)}</Routes>} /></Signed>;
  return (
    <>
      <Routes location={ask ? under : undefined}>
        {screenRoutes(demo)}
        {!ask && <Route path="*" element={<Root />} />}
      </Routes>
      {!demo && <LiveAskSheet back={back} open={Boolean(ask)} />}
    </>
  );
}

export default function App({ mode = appMode }: { mode?: AppMode }) {
  const admin = useMatch("/admin/*");
  const demo = mode === "demo";
  if (admin && !demo) return <Suspense fallback={<main role="status">Loading administrator dashboard…</main>}><AdminRoutes /></Suspense>;
  return (
    <StoreProvider key={mode} mode={mode}>
      <div className="stage">
        <div className={demo ? "phone has-demo-indicator" : "phone"} role="application" aria-label="WayFinder app">
          {demo && <div className="demo-indicator">Demo Mode</div>}
          <div className="screen" id="app" aria-live="polite">
            {admin ? <Unavailable title="Admin dashboard" message="Administration requires Live Mode." /> : <Screens />}
          </div>
          {demo && <PushHost />}
        </div>
      </div>
    </StoreProvider>
  );
}
