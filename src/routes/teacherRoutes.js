import { Router } from "express";
import {
  getMyProfile,
  saveMyProfile,
  listApprovedTeachers,
} from "../controllers/teacherController.js";
import { protect, restrictTo } from "../middleware/auth.js";

const router = Router();

router.get("/", protect, restrictTo("student"), listApprovedTeachers);

router.get("/me", protect, restrictTo("teacher"), getMyProfile);
router.put("/me", protect, restrictTo("teacher"), saveMyProfile);

export default router;