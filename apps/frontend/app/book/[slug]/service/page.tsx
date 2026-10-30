import { ServiceSelection } from "@/components/booking/ServiceSelection";
import { BookingShell } from "@/components/layout/BookingShell";
import { notFound } from "next/navigation";
import { LoadError } from "@/components/booking/LoadError";
import { isMockMode } from "@/lib/api";
import { loadPublic } from "@/lib/public/load";
import { endpoints } from "@/lib/endpoints";
import { mockServices } from "@/lib/mock-data";
import type { Service } from "@/types/service";

async function loadServices(slug: string) {
  if (isMockMode()) return { status: "ok" as const, data: mockServices };
  return loadPublic<Service[]>(endpoints.public.services(slug));
}

export default async function ServiceSelectionPage({ params }: { params: Promise<{ slug: string }> }) {
  const { slug } = await params;
  const result = await loadServices(slug);
  if (result.status === "missing") notFound();
  return (
    <BookingShell currentStep={1}>
      {result.status === "error" ? (
        <LoadError href={`/book/${slug}/service`} />
      ) : (
        <ServiceSelection slug={slug} services={result.data} />
      )}
    </BookingShell>
  );
}
