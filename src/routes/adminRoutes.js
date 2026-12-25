import { Router } from "express";
import { protect, restrictTo } from "../middleware/auth.js";
import { listTeachers } from "../controllers/adminController.js";

const router = Router();

router.use(protect, restrictTo("admin"));

router.get("/teachers", listTeachers);

export default router;