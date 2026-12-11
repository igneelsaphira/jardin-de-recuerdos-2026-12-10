# Jardín de Huellas

Un jardín virtual para recordar mascotas queridas con una lápida, su historia y fechas opcionales.

## Activar el jardín

1. En Supabase, abre **SQL Editor** y ejecuta `schema.sql`. Es idempotente: en la tabla ya existente conserva los recuerdos previos como aprobados y pone los envíos nuevos en revisión.
2. En **Authentication → Sign In / Providers**, habilita **Allow anonymous sign-ins**. La app crea una sesión anónima al enviar; no pide nombre, correo ni contraseña.
3. En `index.html`, configura `SUPABASE_URL` y `SUPABASE_ANON_KEY` con la Project URL y la publishable/anon key de **Project Settings → API**. Nunca pegues una `service_role` o secret key en este archivo.
4. Publica con Vercel o GitHub Pages.

## Revisar recuerdos

Los nuevos recuerdos quedan con estado `pending` y no son visibles en el jardín. En Supabase, abre **Table Editor → memorials**, filtra por `status = pending` y cambia a `approved` para publicar o `rejected` para descartarlo. También se pueden revisar en SQL Editor:

```sql
-- Aprobar un recuerdo después de revisarlo
update public.memorials set status = 'approved' where id = 'UUID_DEL_RECUERDO';

-- Rechazarlo
update public.memorials set status = 'rejected' where id = 'UUID_DEL_RECUERDO';
```

La web pública no tiene permisos para aprobar, editar o borrar recuerdos. Solo muestra los aprobados.

## Controles antiabuso incluidos

- La base de datos solo acepta envíos autenticados de sesiones anónimas y fuerza el estado `pending`.
- Cada sesión puede enviar 1 recuerdo cada 10 minutos y hasta 5 en 24 horas; el límite se aplica en PostgreSQL.
- Campo trampa en el formulario y un límite adicional por navegador.
- Límites de longitud, especie permitida, fechas en orden y bloqueo de enlaces/correos en nombre e historia.
- RLS oculta recuerdos pendientes y bloquea cambios desde la web pública.

Para reducir la creación automatizada de cuentas anónimas, configura CAPTCHA/Cloudflare Turnstile en **Authentication → Bot and Abuse Protection**. Supabase también aplica su límite por IP a los inicios anónimos. Supabase no limpia esas cuentas automáticamente; si el jardín crece, conviene programar una limpieza de usuarios anónimos antiguos que ya no tengan recuerdos asociados.

La app usa Supabase Database y Realtime. Los visitantes deben aceptar explícitamente que la historia se publicará si se aprueba.

