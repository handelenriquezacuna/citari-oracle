import { notFound } from "next/navigation";
import Link from "next/link";
import { BookingShell } from "@/components/layout/BookingShell";
import { buttonVariants } from "@/components/ui/button";
import { LoadError } from "@/components/booking/LoadError";
import { isMockMode } from "@/lib/api";
import { bookingStatusLabels } from "@/lib/labels";
import { loadPublic } from "@/lib/public/load";
import { endpoints } from "@/lib/endpoints";
import { mockBookings } from "@/lib/mock-data";
import type { Booking } from "@/types/booking";

async function loadBooking(code: string) {
  if (isMockMode()) {
    return {
      status: "ok" as const,
      data: mockBookings.find((item) => item.trackingCode === code) || mockBookings[0]
    };
  }
  return loadPublic<Booking>(endpoints.track.get(code));
}

function formatDate(iso: string): string {
  const [y, m, d] = iso.slice(0, 10).split("-").map(Number);
  if (!y || !m || !d) return iso;
  return new Date(y, m - 1, d).toLocaleDateString("es-CR", {
    weekday: "long",
    day: "numeric",
    month: "long",
    year: "numeric"
  });
}

const hhmm = (t: string) => t.slice(0, 5);

export default async function TrackPage({ params }: { params: Promise<{ code: string }> }) {
  const { code } = await params;
  const result = await loadBooking(code);
  if (result.status === "missing") notFound();
  if (result.status === "error") {
    return (
      <BookingShell>
        <LoadError href={`/track/${code}`} />
      </BookingShell>
    );
  }
  const booking = result.data;
  const open = booking.status !== "cancelled" && booking.status !== "completed";
  const notes = booking.customerNotes || booking.notes;

  const rows: [string, string][] = [
    ["Codigo", booking.trackingCode],
    ["Cliente", booking.customerName],
    ["Servicio", booking.serviceName],
    ["Fecha", formatDate(booking.bookingDate)],
    [
      "Hora",
      booking.endTime ? `${hhmm(booking.startTime)} - ${hhmm(booking.endTime)}` : hhmm(booking.startTime)
    ],
    ...(booking.locationName ? ([["Sede", booking.locationName]] as [string, string][]) : []),
    ["Estado", bookingStatusLabels[booking.status] ?? booking.status],
    ...(notes ? ([["Notas", notes]] as [string, string][]) : [])
  ];

  return (
    <BookingShell>
      <div className="rounded-3xl border border-border bg-card p-8 shadow-soft">
        <span className="inline-flex items-center gap-2 rounded-full bg-primary/10 px-4 py-1.5 text-xs font-semibold text-primary">
          <span className="h-1.5 w-1.5 rounded-full bg-primary" />
          Reserva encontrada
        </span>
        <h1 className="mt-4 font-serif text-3xl font-medium tracking-tight">Detalle de tu cita</h1>

        <dl className="mt-6 divide-y divide-border">
          {rows.map(([label, value]) => (
            <div key={label} className="flex items-center justify-between gap-4 py-3 text-sm">
              <dt className="text-muted-foreground">{label}</dt>
              <dd className="text-right font-medium">{value}</dd>
            </div>
          ))}
        </dl>

        {open ? (
        <div className="mt-6 flex flex-wrap gap-3">
          <Link href={`/track/${booking.trackingCode}/reschedule`} className={buttonVariants()}>
            Reagendar
          </Link>
          <Link
            href={`/track/${booking.trackingCode}/cancel`}
            className={buttonVariants({ variant: "outline" })}
          >
            Cancelar
          </Link>
        </div>
        ) : (
          <p className="mt-6 text-sm text-muted-foreground">Esta reserva ya no admite cambios.</p>
        )}
      </div>
    </BookingShell>
  );
}
