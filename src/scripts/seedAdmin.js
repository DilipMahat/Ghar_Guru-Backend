import "dotenv/config";
import dns from "dns";
import mongoose from "mongoose";
import bcrypt from "bcryptjs";
import User from "../models/User.js";

dns.setServers(["8.8.8.8", "1.1.1.1"]);

const run = async () => {
  const email = (process.env.ADMIN_EMAIL || "").toLowerCase().trim();
  const password = process.env.ADMIN_PASSWORD || "";

  if (!email || !password) {
    console.error("Please set ADMIN_EMAIL and ADMIN_PASSWORD in the .env file");
    process.exit(1);
  }

  await mongoose.connect(process.env.MONGO_URI);

  const existing = await User.findOne({ email });

  if (existing) {
    // the account is already there: just make sure it is an admin
    await User.updateOne({ _id: existing._id }, { role: "admin" });
    console.log("Admin account already existed, role is admin:", email);
  } else {
    const hash = await bcrypt.hash(password, 10);
    await User.create({ name: "Admin", email, password: hash, role: "admin" });
    console.log("Admin account created:", email);
  }

  await mongoose.disconnect();
};

run().catch((err) => {
  console.error("Seed failed:", err.message);
  process.exit(1);
});