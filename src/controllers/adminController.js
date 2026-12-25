import TutorProfile from "../../../Database/models/TutorProfile.js";

const VALID_STATUSES = ["pending", "approved", "rejected"];

export async function listTeachers(req, res) {
  const { status } = req.query;

  const filter = {};
  if (status !== undefined) {
    if (!VALID_STATUSES.includes(status)) {
      return res
        .status(400)
        .json({ message: "status must be pending, approved or rejected" });
    }
    filter.verifyStatus = status;
  }

  const teachers = await TutorProfile.find(filter)
    .populate("user", "name email phone address")
    .sort({ createdAt: -1 });

  res.json({ count: teachers.length, teachers });
}

export async function setVerification(req, res) {
  const { status, reason } = req.body;

  if (status !== "approved" && status !== "rejected") {
    return res
      .status(400)
      .json({ message: "status must be approved or rejected" });
  }

  const cleanReason = typeof reason === "string" ? reason.trim() : "";
  if (status === "rejected" && cleanReason === "") {
    return res
      .status(400)
      .json({ message: "A reason is required when rejecting a tutor" });
  }

  let profile;
  try {
    profile = await TutorProfile.findById(req.params.id);
  } catch (err) {
    if (err.name === "CastError") {
      return res.status(400).json({ message: "Invalid tutor profile id" });
    }
    throw err;
  }

  if (!profile) {
    return res.status(404).json({ message: "Tutor profile not found" });
  }

  profile.verifyStatus = status;
  profile.rejectReason = status === "rejected" ? cleanReason : "";
  await profile.save();

  res.json({ teacher: profile });
}