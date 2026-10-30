import Link from "next/link";
import { buttonVariants } from "@/components/ui/button";
import { PUBLIC_LOAD_ERROR } from "@/lib/public/load";

export function LoadError({ href }: { href: string }) {
  return (
    <div className="rounded-3xl border border-border bg-card p-8 text-center shadow-soft" role="alert">
      <h1 className="font-serif text-2xl font-medium tracking-tight">{PUBLIC_LOAD_ERROR}</h1>
      <p className="mt-2 text-sm text-muted-foreground">El servicio no esta disponible por ahora.</p>
      <Link href={href} className={`${buttonVariants()} mt-6`}>
        Reintentar
      </Link>
    </div>
  );
}
