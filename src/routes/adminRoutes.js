import { Router } from "express";
import { protect, restrictTo } from "../middleware/auth.js";
import { listTeachers, setVerification, listUsers, setSuspension } from "../controllers/adminController.js";
import { downloadDocument } from "../controllers/adminDocumentController.js";

const router = Router();

router.use(protect, restrictTo("admin"));

router.get("/teachers", listTeachers);
router.patch("/teachers/:id/verification", setVerification);
router.get("/teachers/:id/documents/:docId", downloadDocument);
router.get("/users", listUsers);
router.patch("/users/:id/suspension", setSuspension);

export default router;