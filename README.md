# Gym Data · Recorrido

App web para el recorrido quincenal de mantenimiento y limpieza de un gimnasio: checklist por sector, fotos, dictado por voz e informes por área (mail, WhatsApp, compartir con fotos).

Sitio estático (HTML + supabase-js), sin build.

## Puesta en marcha
1. Crear un proyecto en Supabase y correr `supabase/schema.sql` en el SQL Editor.
2. Completar `config.js` con la URL del proyecto y la publishable (anon) key.
3. En Supabase → Authentication, crear tu usuario (o usar "Crear cuenta" en la app) y después desactivar los registros abiertos.
4. Desplegar en Vercel como proyecto estático (Framework: Other, sin comando de build).
