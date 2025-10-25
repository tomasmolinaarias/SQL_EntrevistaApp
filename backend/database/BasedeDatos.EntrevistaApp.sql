CREATE EXTENSION IF NOT EXISTS "pgcrypto";

-- =========================================================
-- 1) Núcleo de cuentas y perfil
-- =========================================================
CREATE TABLE
    usuario (
        usuario_id UUID PRIMARY KEY DEFAULT gen_random_uuid()
        correo VARCHAR(320) NOT NULL UNIQUE,
        contrasena VARCHAR(255) NOT NULL,
        nombre VARCHAR(120),
        estado VARCHAR(20) NOT NULL DEFAULT 'activo',
        fecha_creacion TIMESTAMPTZ NOT NULL DEFAULT now (),
        idioma VARCHAR(10) NOT NULL DEFAULT 'es'
    );

CREATE TABLE
    perfil_usuario (
        id_Perfil UUID NOT NULL DEFAULT gen_random_uuid(),
        usuario_id DEFAULT  PRIMARY KEY REFERENCES usuario (usuario_id) ON DELETE CASCADE,
        nivel_experiencia VARCHAR(40),
        area VARCHAR(60),
        flags_accesibilidad JSON,
        notas TEXT,
        pais VARCHAR(10),
        fecha_actualizacion TIMESTAMPTZ NOT NULL DEFAULT now ()
    );

CREATE TABLE
    consentimiento (
        consentimiento_id UUID PRIMARY KEY DEFAULT ,
        usuario_id INT NOT NULL REFERENCES usuario (usuario_id) ON DELETE CASCADE,
        alcance JSON,
        fecha_otorgado TIMESTAMPTZ NOT NULL DEFAULT now (),
        fecha_revocado TIMESTAMPTZ
    );

-- =========================================================
-- 2) Suscripciones y pagos
-- =========================================================
CREATE TABLE
    suscripcion (
        suscripcion_id UUID PRIMARY KEY DEFAULT,
        usuario_id INT NOT NULL REFERENCES usuario (usuario_id) ON DELETE CASCADE,
        plan VARCHAR(40) NOT NULL, -- mensual, anual, institucional, etc.
        estado BOOLEAN NOT NULL FALSE,
        proveedor VARCHAR(40), -- google_play, stripe, manual
        fecha_inicio TIMESTAMPTZ NOT NULL DEFAULT now (),
        fecha_fin TIMESTAMPTZ,
        fecha_renovacion TIMESTAMPTZ
    );

CREATE TABLE
    pago (
        pago_id UUID PRIMARY KEY DEFAULT,
        suscripcion_id INT NOT NULL REFERENCES suscripcion (suscripcion_id) ON DELETE CASCADE,
        proveedor_ref VARCHAR(128) NOT NULL UNIQUE, -- purchaseToken / payment_intent
        monto_clp INT NOT NULL,
        estado VARCHAR(20) NOT NULL, -- aprobado | fallido | reembolsado
        fecha_creacion TIMESTAMPTZ NOT NULL DEFAULT now ()
    );

-- =========================================================
-- 3) Contenidos: objetivos/cargos y banco de preguntas
-- =========================================================
CREATE TABLE
    objetivo_carrera (
        objetivo_carrera_id UUID PRIMARY KEY DEFAULT,
        nombre_cargo VARCHAR(120) NOT NULL, -- “Analista QA”, “Administrador”, etc.
        descripcion TEXT,
        etiquetas JSONB, -- tags
        activo BOOLEAN NOT NULL DEFAULT TRUE,
        fecha_creacion TIMESTAMPTZ NOT NULL DEFAULT now ()
    );

CREATE INDEX objetivo_carrera_gin_tags ON objetivo_carrera USING GIN (etiquetas);

CREATE TABLE
    pregunta (
        pregunta_id UUID PRIMARY KEY DEFAULT ,
        eje_tematica VARCHAR(120), -- tema o categoría
        enunciado TEXT NOT NULL,
        nivel VARCHAR(30), -- trainer | junior | semiSenior | senior
        tipo VARCHAR(30), -- abierta | alternativa | mixto
        etiquetas JSONB,
        activa BOOLEAN NOT NULL DEFAULT TRUE,
        fecha_creacion TIMESTAMPTZ NOT NULL DEFAULT now ()
    );

CREATE INDEX pregunta_gin_tags ON pregunta USING GIN (etiquetas);

-- =========================================================
-- 4) Pruebas (tests) y sus intentos
-- =========================================================
CREATE TABLE
    prueba (
        prueba_id UUID PRIMARY KEY DEFAULT ,
        nombre VARCHAR(120) NOT NULL,
        tipo VARCHAR(40) NOT NULL, -- nivelacion | aprendizaje
        area VARCHAR(60),
        nivel VARCHAR(30),
        activo BOOLEAN NOT NULL DEFAULT TRUE,
        fecha_creacion TIMESTAMPTZ NOT NULL DEFAULT now ()
    );

CREATE TABLE
    prueba_pregunta (
        prueba_pregunta_id UUID PRIMARY KEY DEFAULT ,
        prueba_id UUID NOT NULL REFERENCES prueba (prueba_id) ON DELETE CASCADE,
        pregunta_id UUID NOT NULL REFERENCES pregunta (pregunta_id) ON DELETE RESTRICT,
        orden INT NOT NULL,
        peso NUMERIC(5, 2) DEFAULT 1.0, -- ponderación
        opciones JSONB, -- para alternativa
        clave_correcta JSONB -- respuesta correcta
    );

CREATE UNIQUE INDEX uq_prueba_pregunta_orden ON prueba_pregunta (prueba_id, orden);

CREATE TABLE
    intento_prueba (
        intento_id UUID PRIMARY KEY DEFAULT ,
        prueba_id UUID NOT NULL REFERENCES prueba (prueba_id) ON DELETE CASCADE,
        usuario_id UUID NOT NULL REFERENCES usuario (usuario_id) ON DELETE CASCADE,
        fecha_inicio TIMESTAMPTZ NOT NULL DEFAULT now (),
        fecha_fin TIMESTAMPTZ,
        puntaje_general NUMERIC(6, 2),
        recomendaciones TEXT
    );

CREATE INDEX intento_prueba_user_idx ON intento_prueba (usuario_id, prueba_id);

CREATE TABLE
    respuesta_prueba (
        respuesta_prueba_id UUID PRIMARY KEY DEFAULT ,
        intento_id UUID NOT NULL REFERENCES intento_prueba (intento_id) ON DELETE CASCADE,
        prueba_pregunta_id UUID NOT NULL REFERENCES prueba_pregunta (prueba_pregunta_id) ON DELETE CASCADE,
        respuesta JSONB,
        es_correcta BOOLEAN,
        feedback_opcional TEXT
    );

CREATE UNIQUE INDEX uq_respuesta_prueba_item ON respuesta_prueba (intento_id, prueba_pregunta_id);

-- =========================================================
-- 5) Sesiones de entrevista (chat) y feedback
-- =========================================================
CREATE TABLE
    sesion_entrevista (
        sesion_id UUID PRIMARY KEY DEFAULT ,
        usuario_id UUID NOT NULL REFERENCES usuario (usuario_id) ON DELETE CASCADE,
        objetivo_carrera_id UUID REFERENCES objetivo_carrera (objetivo_carrera_id),
        modo VARCHAR(40), -- tecnica | blandas
        area VARCHAR(60),
        nivel VARCHAR(30),
        fecha_inicio TIMESTAMPTZ NOT NULL DEFAULT now (),
        fecha_fin TIMESTAMPTZ,
        es_premium BOOLEAN NOT NULL DEFAULT FALSE,
        puntaje_general NUMERIC(6, 2),
        metadata JSONB
    );

CREATE INDEX sesion_entrevista_user_idx ON sesion_entrevista (usuario_id, fecha_inicio DESC);

CREATE TABLE
    sesion_pregunta (
        sesion_pregunta_id UUID PRIMARY KEY DEFAULT ,
        sesion_id UUID NOT NULL REFERENCES sesion_entrevista (sesion_id) ON DELETE CASCADE,
        pregunta_id UUID REFERENCES pregunta (pregunta_id),
        orden INT NOT NULL,
        texto_pregunta TEXT NOT NULL,
        tipo VARCHAR(30),
        metadata JSONB,
        fecha_creacion TIMESTAMPTZ NOT NULL DEFAULT now ()
    );

CREATE UNIQUE INDEX uq_sesion_pregunta_orden ON sesion_pregunta (sesion_id, orden);

CREATE TABLE
    respuesta (
        respuesta_id UUID PRIMARY KEY DEFAULT ,
        sesion_pregunta_id UUID NOT NULL REFERENCES sesion_pregunta (sesion_pregunta_id) ON DELETE CASCADE,
        usuario_id UUID NOT NULL REFERENCES usuario (usuario_id) ON DELETE CASCADE,
        texto TEXT NOT NULL,
        tokens_in INT,
        tokens_out INT,
        fecha_creacion TIMESTAMPTZ NOT NULL DEFAULT now ()
    );

CREATE UNIQUE INDEX uq_respuesta_por_pregunta ON respuesta (sesion_pregunta_id);

CREATE TABLE
    retroalimentacion (
        retroalimentacion_id UUID PRIMARY KEY DEFAULT ,
        respuesta_id UUID NOT NULL REFERENCES respuesta (respuesta_id) ON DELETE CASCADE,
        nivel VARCHAR(20), -- freemium | premium
        feedback JSONB, -- texto estructurado
        aciertos JSONB,
        faltantes JSONB,
        tiempo_entrega_ms INT,
        score NUMERIC(6, 2)
    );

-- =========================================================
-- 6) Instituciones y licencias
-- =========================================================
CREATE TABLE
    institucion (
        institucion_id UUID PRIMARY KEY DEFAULT,
        nombre VARCHAR(240) NOT NULL,
        tipo VARCHAR(40),
        rut VARCHAR(12),
        pais VARCHAR(10),
        website VARCHAR(200),
        activa BOOLEAN NOT NULL DEFAULT TRUE,
        fecha_creacion TIMESTAMPTZ NOT NULL DEFAULT now ()
    );

CREATE TABLE
    institucion_miembro (
        miembro_id UUID PRIMARY KEY DEFAULT unique,
        institucion_id INT NOT NULL REFERENCES institucion (institucion_id) ON DELETE CASCADE,
        usuario_id NOT NULL REFERENCES usuario (usuario_id) ON DELETE CASCADE,
        rol VARCHAR(40), -- admin | docente | alumno
        estado BOOLEAN NOT NULL DEFAULT TRUE,
        fecha_ingreso TIMESTAMPTZ NOT NULL DEFAULT now (),
        fecha_final TIMESTAMPTZ
    );

CREATE TABLE
    licencia_institucional (
        licencia_id UUID PRIMARY KEY DEFAULT unique,
        institucion_id INT NOT NULL REFERENCES institucion (institucion_id) ON DELETE CASCADE,
        plan VARCHAR(40) NOT NULL,
        estado VARCHAR(20) NOT NULL,
        fecha_inicio TIMESTAMPTZ NOT NULL,
        fecha_fin TIMESTAMPTZ,
        seats INT
    );

CREATE TABLE
    licencia_asignacion (
        asignacion_id UUID PRIMARY KEY DEFAULT,
        licencia_id INT NOT NULL REFERENCES licencia_institucional (licencia_id) ON DELETE CASCADE,
        usuario_id INT NOT NULL REFERENCES usuario (usuario_id) ON DELETE CASCADE,
        fecha_asignacion TIMESTAMPTZ NOT NULL DEFAULT now (),
        fecha_fin TIMESTAMPTZ
    );

-- =========================================================
-- 7) Offline cache y auditoría
-- =========================================================
CREATE TABLE
    cache_offline (
        cache_id UUID PRIMARY KEY DEFAULT ,
        usuario_id UUID NOT NULL REFERENCES usuario (usuario_id) ON DELETE CASCADE,
        dispositivo_id VARCHAR(64) NOT NULL, -- ANDROID_ID / installationId
        clave_contenido VARCHAR(120) NOT NULL, -- “historial:YYYY-MM”
        datos JSONB NOT NULL,
        fecha_sincronizacion TIMESTAMPTZ NOT NULL DEFAULT now ()
    );


CREATE TABLE
    log_auditoria (
        log_id UUID PRIMARY KEY DEFAULT ,
        usuario_id UUID REFERENCES usuario (usuario_id) ON DELETE SET NULL,
        tipo VARCHAR(60) NOT NULL, -- auth, pago, sesion, api, etc.
        evento VARCHAR(120) NOT NULL, -- “login_ok”, “init_sesion”, …
        origen VARCHAR(60), -- mobile, backend, webhook
        payload JSONB,
        fecha_creacion TIMESTAMPTZ NOT NULL DEFAULT now ()
    );
