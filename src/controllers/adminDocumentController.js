import path from "path";
import TutorProfile from "../../../Database/models/TutorProfile.js";
import { DOCUMENTS_DIR } from "../middleware/upload.js";

const OBJECT_ID = /^[0-9a-fA-F]{24}$/;

export async function downloadDocument(req, res) {
  const { id, docId } = req.params;

  if (!OBJECT_ID.test(id) || !OBJECT_ID.test(docId)) {
    return res.status(400).json({ message: "Invalid id" });
  }

  const profile = await TutorProfile.findById(id);
  const doc = profile ? profile.documents.id(docId) : null;
  if (!doc) {
    return res.status(404).json({ message: "Document not found" });
  }

  const filePath = path.join(DOCUMENTS_DIR, path.basename(doc.url));
  res.set("X-Content-Type-Options", "nosniff");

  return res.sendFile(filePath, (err) => {
    if (err && !res.headersSent) {
      res.status(404).json({ message: "File is missing on the server" });
    }
  });
}