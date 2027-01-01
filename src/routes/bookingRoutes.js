import { Router } from "express";
import { protect, restrictTo } from "../middleware/auth.js";
import { createBooking, listMyBookings } from "../controllers/bookingController.js";
import { updateBookingStatus } from "../controllers/bookingStatusController.js";

const router = Router();

router.post("/", protect, restrictTo("student"), createBooking);
router.get("/mine", protect, restrictTo("student", "teacher"), listMyBookings);
router.patch("/:id/status", protect, restrictTo("student", "teacher"), updateBookingStatus);

export default router;