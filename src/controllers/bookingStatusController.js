import Booking from "../../../Database/models/Booking.js";

const OBJECT_ID = /^[0-9a-fA-F]{24}$/;

export async function updateBookingStatus(req, res) {
  const { id } = req.params;
  const { status } = req.body || {};

  if (!OBJECT_ID.test(id)) {
    return res.status(400).json({ message: "Invalid booking id" });
  }

  const isTeacher = req.user.role === "teacher";
  const allowedValues = isTeacher ? ["accepted", "declined"] : ["cancelled"];
  const allowedFrom = isTeacher ? ["pending"] : ["pending", "accepted"];
  const ownerField = isTeacher ? "teacher" : "student";

  if (typeof status !== "string" || !allowedValues.includes(status)) {
    return res.status(400).json({ message: `Status must be one of: ${allowedValues.join(", ")}` });
  }

  // only the booking's own tutor or student can find it
  const booking = await Booking.findOne({ _id: id, [ownerField]: req.user._id });
  if (!booking) {
    return res.status(404).json({ message: "Booking not found" });
  }

  if (!allowedFrom.includes(booking.status)) {
    return res.status(409).json({ message: `A ${booking.status} booking cannot be changed to ${status}` });
  }

  // a tutor cannot accept two bookings that use the same slot
  if (status === "accepted") {
    const clash = await Booking.findOne({
      teacher: req.user._id,
      _id: { $ne: booking._id },
      status: { $in: ["accepted", "active"] },
      slots: { $in: booking.slots },
    });
    if (clash) {
      return res.status(409).json({ message: "One of these slots is already taken by another booking" });
    }
  }

  // change only if nobody changed it in the meantime
  const updated = await Booking.findOneAndUpdate(
    { _id: booking._id, status: booking.status },
    { $set: { status } },
    { new: true }
  );
  if (!updated) {
    return res.status(409).json({ message: "This booking was just changed, please refresh" });
  }

  return res.status(200).json({ booking: updated });
}