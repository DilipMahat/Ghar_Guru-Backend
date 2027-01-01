import express from "express";
import cors from "cors";
import morgan from "morgan";
import authRoutes from "./routes/authRoutes.js";
import teacherRoutes from "./routes/teacherRoutes.js";
import adminRoutes from "./routes/adminRoutes.js";
import bookingRoutes from "./routes/bookingRoutes.js";

const app = express();

// middleware
app.use(cors());
app.use(express.json());
app.use(morgan("dev"));

// health route
app.get("/api/health", (req, res) => {
  res.json({
    ok: true,
    service: "gharguru-api",
    time: new Date().toISOString(),
  });
});

// auth routes
app.use("/api/auth", authRoutes);

// teacher routes
app.use("/api/teachers", teacherRoutes);

// admin routes
app.use("/api/admin", adminRoutes);

// booking routes
app.use("/api/bookings", bookingRoutes);

// 404 handler (after all routes)
app.use((req, res) => {
  res.status(404).json({
    message: `Route not found: ${req.method} ${req.originalUrl}`,
  });
});

// error handler (4 params, always last)
app.use((err, req, res, next) => {
  res.status(err.status || 500).json({ message: err.message });
});

export default app;