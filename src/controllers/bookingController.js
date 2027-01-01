import TutorProfile from "../../../Database/models/TutorProfile.js";
import Booking from "../../../Database/models/Booking.js";

const OBJECT_ID = /^[0-9a-fA-F]{24}$/;
const OPEN_STATUSES = ["pending", "accepted", "active"];
const ALL_STATUSES = ["pending", "accepted", "declined", "cancelled", "active", "completed"];

function normalize(text) {
  return text.trim().toLowerCase();
}

export async function createBooking(req, res) {
  const { tutorId, subject, slots, message } = req.body || {};

  if (typeof tutorId !== "string" || !OBJECT_ID.test(tutorId)) {
    return res.status(400).json({ message: "A valid tutorId is required" });
  }
  if (typeof subject !== "string" || subject.trim() === "") {
    return res.status(400).json({ message: "Subject is required" });
  }
  if (!Array.isArray(slots) || slots.length < 1 || slots.length > 6 || !slots.every((s) => typeof s === "string")) {
    return res.status(400).json({ message: "Choose between 1 and 6 weekly slots" });
  }
  if (message !== undefined && (typeof message !== "string" || message.length > 300)) {
    return res.status(400).json({ message: "Message must be text of at most 300 characters" });
  }

  const profile = await TutorProfile.findById(tutorId);
  if (!profile || profile.verifyStatus !== "approved") {
    return res.status(404).json({ message: "Tutor not found" });
  }

  // the subject must be one this tutor teaches
  const subjectMatch = profile.subjects.find((s) => normalize(s) === normalize(subject));
  if (!subjectMatch) {
    return res.status(400).json({ message: "This tutor does not teach that subject" });
  }

  // every slot must be one this tutor offers, and none repeated
  const offered = new Map(profile.availability.map((a) => [normalize(a), a]));
  const chosen = [];
  for (const slot of slots) {
    const official = offered.get(normalize(slot));
    if (!official) {
      return res.status(400).json({ message: `This tutor does not offer the slot: ${slot}` });
    }
    if (chosen.includes(official)) {
      return res.status(400).json({ message: "Each slot can be chosen only once" });
    }
    chosen.push(official);
  }

  // one open booking per student, tutor and subject
  const existing = await Booking.findOne({
    student: req.user._id,
    teacher: profile.user,
    subject: subjectMatch,
    status: { $in: OPEN_STATUSES },
  });
  if (existing) {
    return res.status(409).json({ message: "You already have an open booking with this tutor for that subject" });
  }

  const booking = await Booking.create({
    student: req.user._id,
    teacher: profile.user,
    subject: subjectMatch,
    slots: chosen,
    monthlyFee: profile.monthlyFee,
    message: typeof message === "string" ? message.trim() : "",
  });

  return res.status(201).json({ booking });
}

export async function listMyBookings(req, res) {
  const { status } = req.query;

  const isStudent = req.user.role === "student";
  const filter = isStudent ? { student: req.user._id } : { teacher: req.user._id };

  if (status !== undefined) {
    if (typeof status !== "string" || !ALL_STATUSES.includes(status)) {
      return res.status(400).json({ message: "Invalid status" });
    }
    filter.status = status;
  }

  // each person only sees the name of the other side
  const otherSide = isStudent ? "teacher" : "student";

  const bookings = await Booking.find(filter)
    .populate(otherSide, "name")
    .sort({ createdAt: -1 });

  return res.status(200).json({ count: bookings.length, bookings });
}