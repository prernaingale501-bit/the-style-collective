import { RouterProvider } from "@tanstack/react-router";
import { StrictMode } from "react";
import { createRoot } from "react-dom/client";

import { getRouter } from "./router";
import "./styles.css";

const rootElement = document.getElementById("root");

if (!rootElement) {
  throw new Error("Missing root element for the GitHub Pages app.");
}

createRoot(rootElement).render(
  <StrictMode>
    <RouterProvider router={getRouter("/the-style-collective")} />
  </StrictMode>,
);
