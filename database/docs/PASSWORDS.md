# Credenciales de desarrollo

## Superadmins (50)

Todos los superadmins usan la misma contraseña: **Admin123**

Las columnas de nombre son `nombre`, `apellido_1` y `apellido_2` (opcional).

### Cuentas del equipo (5)

| Cuenta | Correo | Password |
|--------|--------|----------|
| Integrante 1 | melanie.campos@citari.admin | Admin123 |
| Integrante 2 | isaac.chavez@citari.admin | Admin123 |
| Integrante 3 | luna.delgado@citari.admin | Admin123 |
| Integrante 4 | handel.enriquez@citari.admin | Admin123 |
| Integrante 5 | jeferson.fuentes@citari.admin | Admin123 |

### Superadmins de prueba (45)

Correos `superadmin06@citari.local` a `superadmin50@citari.local`, generados de forma
determinista por `scripts/gen-seed.py` con nombres/apellidos de prueba y el
mismo hash literal de Admin123.

## Dueños de negocio (50)

Todos los dueños usan la misma contraseña: **bowner123**

Ejemplo: `adriana.ramirez@email.com` / `bowner123`

## Algoritmo de hash

bcrypt con 12 rondas (salt generado automáticamente). Los hashes se generan con
Python `bcrypt` y se insertan como literales en el seed script
(`database/scripts/03-seed-data.sql`, emitido por `scripts/gen-seed.py`).

Formato del hash: `$2b$12$<salt+hash_base64>`
