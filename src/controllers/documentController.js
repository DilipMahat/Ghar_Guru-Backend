import fs from "fs/promises";
import TutorProfile from "../../../Database/models/TutorProfile.js";

const MAX_DOCUMENTS = 5;

async function removeFile(file) {
  if (file) await fs.unlink(file.path).catch(() => {});
}

export async function addMyDocument(req, res) {
  if (!req.file) {
    return res.status(400).json({ message: "Please choose a file (field name: document)" });
  }

  const rawName = typeof req.body?.name === "string" ? req.body.name.trim() : "";
  const label = rawName.slice(0, 100) || "Document";

  const profile = await TutorProfile.findOne({ user: req.user._id });
  if (!profile) {
    await removeFile(req.file);
    return res.status(404).json({ message: "Create your profile first" });
  }

  if (profile.documents.length >= MAX_DOCUMENTS) {
    await removeFile(req.file);
    return res.status(400).json({ message: `You can upload at most ${MAX_DOCUMENTS} documents` });
  }

  profile.documents.push({ name: label, url: req.file.filename });
  await profile.save();

  return res.status(201).json({ documents: profile.documents });
}