import multer from "multer";
import path from "path";
import fs from "fs";
import crypto from "crypto";
import { fileURLToPath } from "url";

const __dirname = path.dirname(fileURLToPath(import.meta.url));

export const DOCUMENTS_DIR = path.join(__dirname, "..", "..", "uploads", "documents");
fs.mkdirSync(DOCUMENTS_DIR, { recursive: true });

// Only these types are accepted. The saved extension comes from this list,
// never from the name the user sent.
const ALLOWED = {
  "application/pdf": ".pdf",
  "image/jpeg": ".jpg",
  "image/png": ".png",
};

const storage = multer.diskStorage({
  destination: (req, file, cb) => cb(null, DOCUMENTS_DIR),
  filename: (req, file, cb) => cb(null, `${crypto.randomUUID()}${ALLOWED[file.mimetype]}`),
});

function fileFilter(req, file, cb) {
  if (ALLOWED[file.mimetype]) return cb(null, true);
  return cb(new Error("INVALID_TYPE"));
}

const uploader = multer({
  storage,
  fileFilter,
  limits: { fileSize: 5 * 1024 * 1024, files: 1 },
}).single("document");

export function uploadDocument(req, res, next) {
  uploader(req, res, (err) => {
    if (!err) return next();

    if (err.code === "LIMIT_FILE_SIZE") {
      return res.status(400).json({ message: "File is too large (max 5 MB)" });
    }
    if (err.message === "INVALID_TYPE") {
      return res.status(400).json({ message: "Only PDF, JPG or PNG files are allowed" });
    }
    if (err instanceof multer.MulterError) {
      return res.status(400).json({ message: "Upload failed" });
    }
    return next(err);
  });
}