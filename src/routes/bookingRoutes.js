import { Router } from "express";
import { protect, restrictTo } from "../middleware/auth.js";
import { createBooking, listMyBookings } from "../controllers/bookingController.js";

const router = Router();

router.post("/", protect, restrictTo("student"), createBooking);
router.get("/mine", protect, restrictTo("student", "teacher"), listMyBookings);

export default router;