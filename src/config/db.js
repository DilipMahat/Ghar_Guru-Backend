import dns from "node:dns";
import mongoose from "mongoose";

// some ISPs' DNS can't resolve Atlas SRV records, so use public DNS
dns.setServers(["8.8.8.8", "1.1.1.1"]);

const connectDB = async () => {
  const conn = await mongoose.connect(process.env.MONGO_URI);
  console.log(`MongoDB connected: ${conn.connection.host}`);
};

export default connectDB;