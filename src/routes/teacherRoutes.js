import { Router } from "express";
import { protect, restrictTo } from "../middleware/auth.js";
import { uploadDocument } from "../middleware/upload.js";
import { getMyProfile, saveMyProfile, listApprovedTeachers } from "../controllers/teacherController.js";
import { addMyDocument } from "../controllers/documentController.js";

const router = Router();

router.get("/", protect, restrictTo("student"), listApprovedTeachers);
router.get("/me", protect, restrictTo("teacher"), getMyProfile);
router.put("/me", protect, restrictTo("teacher"), saveMyProfile);
router.post("/me/documents", protect, restrictTo("teacher"), uploadDocument, addMyDocument);

export default router;