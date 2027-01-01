import { Router } from "express";
import { protect, restrictTo } from "../middleware/auth.js";
import { createBooking } from "../controllers/bookingController.js";

const router = Router();

router.post("/", protect, restrictTo("student"), createBooking);

export default router;