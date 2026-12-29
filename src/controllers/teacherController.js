import TutorProfile from "../../../Database/models/TutorProfile.js";

export async function getMyProfile(req, res) {
  const profile = await TutorProfile.findOne({ user: req.user._id });
  if (!profile) {
    return res.status(404).json({ message: "Profile not created yet" });
  }
  return res.status(200).json({ profile });
}

export async function saveMyProfile(req, res) {
  const { subjects, monthlyFee, area, bio, availability, lat, lng } = req.body || {};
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

  if (lat !== undefined || lng !== undefined) {
    if (
      typeof lat !== "number" || typeof lng !== "number" ||
      lat < -90 || lat > 90 || lng < -180 || lng > 180
    ) {
      return res.status(400).json({ message: "lat and lng must both be valid numbers" });
    }
    updates.location = { type: "Point", coordinates: [lng, lat] };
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

function readNumber(value) {
  if (typeof value !== "string" || value.trim() === "") return NaN;
  return Number(value);
}

export async function listApprovedTeachers(req, res) {
  const { subject, area, lat, lng, maxKm } = req.query;

  const filter = { verifyStatus: "approved" };

  if (typeof subject === "string" && subject.trim() !== "") {
    filter.subjects = new RegExp(`^${escapeRegex(subject.trim())}$`, "i");
  }
  if (typeof area === "string" && area.trim() !== "") {
    filter.area = new RegExp(escapeRegex(area.trim()), "i");
  }

  // Nearest-first search when the student sends a location
  if (lat !== undefined || lng !== undefined) {
    const latNum = readNumber(lat);
    const lngNum = readNumber(lng);

    if (
      !Number.isFinite(latNum) || !Number.isFinite(lngNum) ||
      latNum < -90 || latNum > 90 || lngNum < -180 || lngNum > 180
    ) {
      return res.status(400).json({ message: "lat and lng must both be valid numbers" });
    }

    const geoStage = {
      near: { type: "Point", coordinates: [lngNum, latNum] },
      distanceField: "distanceMeters",
      spherical: true,
      key: "location",
      query: filter,
    };

    if (maxKm !== undefined) {
      const maxNum = readNumber(maxKm);
      if (!Number.isFinite(maxNum) || maxNum <= 0) {
        return res.status(400).json({ message: "maxKm must be a positive number" });
      }
      geoStage.maxDistance = maxNum * 1000;
    }

    const teachers = await TutorProfile.aggregate([
      { $geoNear: geoStage },
      {
        $lookup: {
          from: "users",
          localField: "user",
          foreignField: "_id",
          pipeline: [{ $project: { name: 1 } }],
          as: "user",
        },
      },
      { $unwind: "$user" },
      { $addFields: { distanceKm: { $round: [{ $divide: ["$distanceMeters", 1000] }, 1] } } },
      { $project: { documents: 0, rejectReason: 0, distanceMeters: 0 } },
    ]);

    return res.status(200).json({ count: teachers.length, teachers });
  }

  const teachers = await TutorProfile.find(filter)
    .populate("user", "name")
    .select("-documents -rejectReason")
    .sort({ averageRating: -1, createdAt: -1 });

  return res.status(200).json({ count: teachers.length, teachers });
}