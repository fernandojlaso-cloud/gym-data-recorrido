# Gym Data · Recorrido

App web para el recorrido quincenal de mantenimiento y limpieza de un gimnasio: checklist por sector, fotos, dictado por voz e informes por área (mail, WhatsApp, compartir con fotos).

Sitio estático (HTML + supabase-js), sin build.

## Puesta en marcha
1. Crear un proyecto en Supabase y correr `supabase/schema.sql` en el SQL Editor.
2. Completar `config.js` con la URL del proyecto y la publishable (anon) key.
3. En Supabase → Authentication, crear tu usuario (o usar "Crear cuenta" en la app) y después desactivar los registros abiertos.
4. Desplegar en Vercel como proyecto estático (Framework: Other, sin comando de build).

## Perfiles y permisos

- La primera cuenta que se crea queda como **dirección** (ve y edita todo). Las demás quedan **pendientes** hasta que la dirección las apruebe en la pestaña **Equipo**.
- En **Equipo** se asigna rol, cargo y sectores. Hay armado rápido para *Coordinadora de pileta* (PILETA + VESTUARIO NIÑAS/NIÑOS) y *Coordinadora de servicio* (el resto). Los sectores son editables por persona.
- Los permisos se aplican en la base (RLS): una coordinadora no puede leer ni escribir sectores que no tiene asignados.
- La pestaña **Registro** muestra la actividad de cada perfil (la dirección ve todos y puede bajarlo a Excel).
- Si ya tenías el schema cargado, volvé a correr `supabase/schema.sql` completo: es idempotente y migra los recorridos anteriores.

## Informe

El informe se baja en **Excel** (hoja Recorrido + hoja Fotos con cada foto rotulada con sector, espacio y tipo). Para WhatsApp, "Preparar fotos" estampa el rótulo en cada imagen y las envía en tandas de 10 (límite del navegador).

## Varios gimnasios

- La app es multi-gimnasio: cada gimnasio tiene sus propios sectores, áreas, perfiles, recorridos y registro, y no ve los de otro (se aplica en la base con RLS).
- Para entrar se piden **email, contraseña y gimnasio** (el nombre; no importan tildes ni mayúsculas).
- **Gimnasio nuevo:** en el acceso, “Mi gimnasio no está: crear gimnasio nuevo”. Quien lo crea queda como dirección y carga los sectores y espacios **una sola vez**: subiendo un Excel (columnas Sector y Espacio, hay plantilla descargable), a mano, o con el modelo de Megatlon Núñez.
- **Equipo de un gimnasio:** cada persona usa “Crear cuenta en este gimnasio” con el nombre exacto; queda pendiente hasta que la dirección le asigne rol y sectores.
- Las cuentas que existían antes quedaron dentro de “Megatlon Núñez”. Hay que volver a correr `supabase/schema.sql` completo (es idempotente).
