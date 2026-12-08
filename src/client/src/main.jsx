import React from "react";
import ReactDOM from "react-dom/client";
import { BrowserRouter } from "react-router-dom";
import { QueryClient, QueryClientProvider } from "@tanstack/react-query";
import { App as AntApp, ConfigProvider } from "antd";
import ruRU from "antd/locale/ru_RU";
import { DemoSessionProvider } from "./context/DemoSessionContext";
import App from "./app/App";
import "./styles/app.css";

document.title = import.meta.env.VITE_APP_NAME || "Игровая платформа";

const client = new QueryClient({
  defaultOptions: {
    queries: { retry: false, refetchOnWindowFocus: false },
    mutations: { retry: false },
  },
});
ReactDOM.createRoot(document.getElementById("root")).render(
  <React.StrictMode>
    <ConfigProvider
      locale={ruRU}
      theme={{ token: { colorPrimary: "#2858bd", borderRadius: 8 } }}
    >
      <AntApp>
        <QueryClientProvider client={client}>
          <BrowserRouter>
            <DemoSessionProvider>
              <App />
            </DemoSessionProvider>
          </BrowserRouter>
        </QueryClientProvider>
      </AntApp>
    </ConfigProvider>
  </React.StrictMode>,
);
