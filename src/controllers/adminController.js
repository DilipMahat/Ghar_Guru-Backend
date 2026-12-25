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