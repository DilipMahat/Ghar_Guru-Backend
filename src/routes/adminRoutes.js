import { Router } from "express";
import { protect, restrictTo } from "../middleware/auth.js";
import {
  listTeachers,
  setVerification,
} from "../controllers/adminController.js";

const router = Router();

router.use(protect, restrictTo("admin"));

router.get("/teachers", listTeachers);
router.patch("/teachers/:id/verification", setVerification);

export default router;