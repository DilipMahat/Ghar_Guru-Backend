import TutorProfile from "../../../Database/models/TutorProfile.js";

export async function getMyProfile(req, res) {
  const profile = await TutorProfile.findOne({ user: req.user._id });
  if (!profile) {
    return res.status(404).json({ message: "Profile not created yet" });
  }
  return res.status(200).json({ profile });
}

export async function saveMyProfile(req, res) {
  const { subjects, monthlyFee, area, bio, availability } = req.body || {};
  const updates = {};

  if (subjects !== undefined) {
    if (!Array.isArray(subjects) || !subjects.every((s) => typeof s === "string")) {
      return res.status(400).json({ message: "Subjects must be a list of text" });
    }
    updates.subjects = subjects.map((s) => s.trim()).filter(Boolean);
  }

  if (monthlyFee !== undefined) {
    if (typeof monthlyFee !== "number" || monthlyFee < 0) {
      return res.status(400).json({ message: "Monthly fee must be a number" });
    }
    updates.monthlyFee = monthlyFee;
  }

  if (area !== undefined) {
    if (typeof area !== "string") {
      return res.status(400).json({ message: "Invalid area" });
    }
    updates.area = area.trim();
  }

  if (bio !== undefined) {
    if (typeof bio !== "string") {
      return res.status(400).json({ message: "Invalid bio" });
    }
    updates.bio = bio.trim();
  }

  if (availability !== undefined) {
    if (!Array.isArray(availability) || !availability.every((a) => typeof a === "string")) {
      return res.status(400).json({ message: "Availability must be a list of text" });
    }
    updates.availability = availability.map((a) => a.trim()).filter(Boolean);
  }

  if (Object.keys(updates).length === 0) {
    return res.status(400).json({ message: "Nothing to update" });
  }

  const profile = await TutorProfile.findOneAndUpdate(
    { user: req.user._id },
    { $set: updates },
    { new: true, upsert: true, runValidators: true, setDefaultsOnInsert: true }
  );

  return res.status(200).json({ profile });
}

function escapeRegex(text) {
  return text.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
}

export async function listApprovedTeachers(req, res) {
  const { subject, area } = req.query;

  const filter = { verifyStatus: "approved" };

  if (typeof subject === "string" && subject.trim() !== "") {
    filter.subjects = new RegExp(`^${escapeRegex(subject.trim())}$`, "i");
  }
  if (typeof area === "string" && area.trim() !== "") {
    filter.area = new RegExp(escapeRegex(area.trim()), "i");
  }

  const teachers = await TutorProfile.find(filter)
    .populate("user", "name")
    .select("-documents -rejectReason")
    .sort({ averageRating: -1, createdAt: -1 });

  return res.status(200).json({ count: teachers.length, teachers });
}