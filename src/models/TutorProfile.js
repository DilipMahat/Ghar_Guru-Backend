import mongoose from "mongoose";

const tutorProfileSchema = new mongoose.Schema(
  {
    user: {
      type: mongoose.Schema.Types.ObjectId,
      ref: "User",
      required: true,
      unique: true,
    },
    subjects: { type: [String], default: [] },
    monthlyFee: { type: Number, default: 0, min: 0 },
    area: { type: String, trim: true, default: "" },
    bio: { type: String, trim: true, default: "" },
    availability: { type: [String], default: [] },
    documents: [
      {
        name: { type: String, trim: true },
        url: { type: String, trim: true },
        uploadedAt: { type: Date, default: Date.now },
      },
    ],
    verifyStatus: {
      type: String,
      enum: ["pending", "approved", "rejected"],
      default: "pending",
    },
    rejectReason: { type: String, trim: true, default: "" },
    averageRating: { type: Number, default: 0 },
    ratingCount: { type: Number, default: 0 },
  },
  { timestamps: true }
);

const TutorProfile = mongoose.model("TutorProfile", tutorProfileSchema);

export default TutorProfile;