"use client";

import { useRouter } from "next/navigation";
import { useEffect } from "react";
import { getAuthToken, isMockMode } from "@/lib/api";

export default function AdminIndexPage() {
  const router = useRouter();
  useEffect(() => {
    router.replace(isMockMode() || getAuthToken() ? "/admin/tenants" : "/admin/login");
  }, [router]);
  return null;
}
