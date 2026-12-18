import bcrypt from "bcryptjs";
import User from "../../../Database/models/User.js";
import { signToken } from "../utils/token.js";

const publicUser = (u) => ({
  id: u._id,
  name: u.name,
  email: u.email,
  role: u.role,
  phone: u.phone,
  address: u.address,
});

export async function signup(req, res) {
  const { name, email, password, phone, address, role } = req.body || {};

  if (!name || !email || !password) {
    return res.status(400).json({ message: "Name, email and password are required" });
  }
  if (typeof name !== "string" || typeof email !== "string" || typeof password !== "string") {
    return res.status(400).json({ message: "Invalid input" });
  }
  if (password.length < 6) {
    return res.status(400).json({ message: "Password must be at least 6 characters" });
  }

  // anyone can sign up as a student or a teacher, but never as an admin
  const safeRole = role === "teacher" ? "teacher" : "student";

  const cleanEmail = email.toLowerCase().trim();
  const exists = await User.findOne({ email: cleanEmail });
  if (exists) {
    return res.status(409).json({ message: "An account with this email already exists" });
  }

  const hashed = await bcrypt.hash(password, 10);

  let user;
  try {
    user = await User.create({
      name,
      email: cleanEmail,
      password: hashed,
      role: safeRole,
      phone,
      address,
    });
  } catch (err) {
    if (err.code === 11000) {
      return res.status(409).json({ message: "An account with this email already exists" });
    }
    throw err;
  }

  const token = signToken(user);
  return res.status(201).json({ token, user: publicUser(user) });
}

export async function login(req, res) {
  const { email, password } = req.body || {};

  if (!email || !password || typeof email !== "string" || typeof password !== "string") {
    return res.status(400).json({ message: "Email and password are required" });
  }

  const user = await User.findOne({ email: email.toLowerCase().trim() }).select("+password");
  if (!user) {
    return res.status(401).json({ message: "Invalid email or password" });
  }

  const matches = await bcrypt.compare(password, user.password);
  if (!matches) {
    return res.status(401).json({ message: "Invalid email or password" });
  }

  if (user.isSuspended) {
    return res.status(403).json({ message: "Your account has been suspended" });
  }

  const token = signToken(user);
  return res.status(200).json({ token, user: publicUser(user) });
}

export async function getMe(req, res) {
  return res.status(200).json({ user: publicUser(req.user) });
}

export async function updateMe(req, res) {
  const { name, phone, address } = req.body || {};
  const updates = {};

  if (name !== undefined) {
    if (typeof name !== "string" || !name.trim()) {
      return res.status(400).json({ message: "Name cannot be empty" });
    }
    updates.name = name.trim();
  }

  if (phone !== undefined) {
    if (typeof phone !== "string") {
      return res.status(400).json({ message: "Invalid phone" });
    }
    updates.phone = phone.trim();
  }

  if (address !== undefined) {
    if (typeof address !== "string") {
      return res.status(400).json({ message: "Invalid address" });
    }
    updates.address = address.trim();
  }

  if (Object.keys(updates).length === 0) {
    return res.status(400).json({ message: "Nothing to update" });
  }

  const user = await User.findByIdAndUpdate(req.user._id, updates, {
    new: true,
    runValidators: true,
  });

  return res.status(200).json({ user: publicUser(user) });
}