import { Suspense } from "react";
import { DatetimeSelection } from "@/components/booking/DatetimeSelection";
import { BookingShell } from "@/components/layout/BookingShell";
import { notFound } from "next/navigation";
import { LoadError } from "@/components/booking/LoadError";
import { isMockMode } from "@/lib/api";
import { loadPublic } from "@/lib/public/load";
import { endpoints } from "@/lib/endpoints";
import { mockAvailability } from "@/lib/mock-data";
import type { AvailabilityBlock } from "@/types/availability";

async function loadAvailability(slug: string, serviceId?: string) {
  if (isMockMode()) return { status: "ok" as const, data: mockAvailability };
  const query = serviceId ? `?serviceId=${encodeURIComponent(serviceId)}` : "";
  return loadPublic<AvailabilityBlock[]>(`${endpoints.public.availability(slug)}${query}`);
}

export default async function DatetimeSelectionPage({
  params,
  searchParams
}: {
  params: Promise<{ slug: string }>;
  searchParams: Promise<{ service?: string }>;
}) {
  const { slug } = await params;
  const { service } = await searchParams;
  const result = await loadAvailability(slug, service);
  if (result.status === "missing") notFound();
  if (result.status === "error") {
    return (
      <BookingShell currentStep={2}>
        <LoadError href={`/book/${slug}/datetime${service ? `?service=${service}` : ""}`} />
      </BookingShell>
    );
  }
  const blocks = result.data;
  return (
    <BookingShell currentStep={2}>
      <Suspense fallback={<p className="text-muted-foreground">Cargando horarios...</p>}>
        <DatetimeSelection slug={slug} blocks={blocks} />
      </Suspense>
    </BookingShell>
  );
}
