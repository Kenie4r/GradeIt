-- ============================================================================
-- CALIFICADOR ACADEMICO - MODELO RELACIONAL V2
-- Motor: PostgreSQL 15+
-- Convenciones: snake_case, BIGINT identity, NUMERIC para puntuaciones.
--
-- IMPORTANTE:
-- 1. Ejecutar en una base de datos nueva.
-- 2. Este script crea el esquema calificador; no migra los datos del modelo viejo.
-- 3. La API debe validar permisos, asignaciones docentes y reglas de negocio.
-- 4. Las vistas excluyen evaluaciones no publicadas.
-- ============================================================================

BEGIN;

CREATE SCHEMA IF NOT EXISTS calificador;
SET search_path TO calificador, public;

-- ============================================================================
-- 1. SEGURIDAD Y USUARIOS
-- ============================================================================

CREATE TABLE app_user (
    id              BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    username        VARCHAR(80)  NOT NULL,
    password_hash   VARCHAR(255) NOT NULL,
    email           VARCHAR(254),
    first_name      VARCHAR(100) NOT NULL,
    last_name       VARCHAR(100) NOT NULL,
    is_active       BOOLEAN NOT NULL DEFAULT TRUE,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    created_by      BIGINT,
    updated_at      TIMESTAMPTZ,
    updated_by      BIGINT,
    CONSTRAINT uq_app_user_username UNIQUE (username),
    CONSTRAINT uq_app_user_email UNIQUE (email),
    CONSTRAINT fk_app_user_created_by FOREIGN KEY (created_by) REFERENCES app_user(id),
    CONSTRAINT fk_app_user_updated_by FOREIGN KEY (updated_by) REFERENCES app_user(id)
);

CREATE TABLE app_role (
    id          BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    code        VARCHAR(40) NOT NULL UNIQUE,
    name        VARCHAR(100) NOT NULL,
    description VARCHAR(500),
    is_active   BOOLEAN NOT NULL DEFAULT TRUE
);

CREATE TABLE app_permission (
    id          BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    code        VARCHAR(80) NOT NULL UNIQUE,
    description VARCHAR(500)
);

CREATE TABLE user_role (
    user_id BIGINT NOT NULL REFERENCES app_user(id),
    role_id BIGINT NOT NULL REFERENCES app_role(id),
    assigned_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (user_id, role_id)
);

CREATE TABLE role_permission (
    role_id       BIGINT NOT NULL REFERENCES app_role(id),
    permission_id BIGINT NOT NULL REFERENCES app_permission(id),
    PRIMARY KEY (role_id, permission_id)
);

-- ============================================================================
-- 2. ESTRUCTURA ACADEMICA
-- ============================================================================

CREATE TABLE academic_level (
    id          BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name        VARCHAR(100) NOT NULL UNIQUE,
    description VARCHAR(500),
    is_active   BOOLEAN NOT NULL DEFAULT TRUE
);

CREATE TABLE grade (
    id               BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    academic_level_id BIGINT NOT NULL REFERENCES academic_level(id),
    name             VARCHAR(100) NOT NULL,
    sort_order       SMALLINT,
    is_active        BOOLEAN NOT NULL DEFAULT TRUE,
    CONSTRAINT uq_grade_level_name UNIQUE (academic_level_id, name),
    CONSTRAINT uq_grade_id_level UNIQUE (id, academic_level_id),
    CONSTRAINT ck_grade_sort_order CHECK (sort_order IS NULL OR sort_order > 0)
);

CREATE TABLE subject (
    id          BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name        VARCHAR(120) NOT NULL UNIQUE,
    description VARCHAR(500),
    is_active   BOOLEAN NOT NULL DEFAULT TRUE
);

CREATE TABLE grade_subject (
    id          BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    grade_id    BIGINT NOT NULL REFERENCES grade(id),
    subject_id  BIGINT NOT NULL REFERENCES subject(id),
    is_active   BOOLEAN NOT NULL DEFAULT TRUE,
    CONSTRAINT uq_grade_subject UNIQUE (grade_id, subject_id),
    CONSTRAINT uq_grade_subject_id_grade UNIQUE (id, grade_id)
);

CREATE TABLE academic_period (
    id          BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name        VARCHAR(100) NOT NULL,
    start_date  DATE NOT NULL,
    end_date    DATE NOT NULL,
    is_active   BOOLEAN NOT NULL DEFAULT TRUE,
    CONSTRAINT ck_academic_period_dates CHECK (end_date >= start_date),
    CONSTRAINT uq_academic_period_name UNIQUE (name)
);

CREATE TABLE student (
    id          BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    carnet      VARCHAR(30) NOT NULL UNIQUE,
    first_name  VARCHAR(100) NOT NULL,
    last_name   VARCHAR(100) NOT NULL,
    is_active   BOOLEAN NOT NULL DEFAULT TRUE,
    created_at  TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    created_by  BIGINT REFERENCES app_user(id),
    updated_at  TIMESTAMPTZ,
    updated_by  BIGINT REFERENCES app_user(id)
);

-- La matrícula es histórica: el estudiante puede cambiar de grado/materia/período.
CREATE TABLE student_enrollment (
    id                BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    student_id        BIGINT NOT NULL REFERENCES student(id),
    grade_subject_id  BIGINT NOT NULL REFERENCES grade_subject(id),
    academic_period_id BIGINT NOT NULL REFERENCES academic_period(id),
    enrollment_status VARCHAR(20) NOT NULL DEFAULT 'ACTIVE',
    enrolled_at       TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT uq_student_enrollment UNIQUE (student_id, grade_subject_id, academic_period_id),
    CONSTRAINT uq_enrollment_context UNIQUE (id, grade_subject_id, academic_period_id),
    CONSTRAINT ck_enrollment_status CHECK (
        enrollment_status IN ('ACTIVE', 'COMPLETED', 'WITHDRAWN')
    )
);

-- Asignación docente a una combinación grado/materia y período.
CREATE TABLE teacher_assignment (
    id                BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    teacher_user_id   BIGINT NOT NULL REFERENCES app_user(id),
    grade_subject_id  BIGINT NOT NULL REFERENCES grade_subject(id),
    academic_period_id BIGINT NOT NULL REFERENCES academic_period(id),
    assigned_at       TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    is_active         BOOLEAN NOT NULL DEFAULT TRUE,
    CONSTRAINT uq_teacher_assignment UNIQUE
        (teacher_user_id, grade_subject_id, academic_period_id)
);

-- ============================================================================
-- 3. ACTIVIDADES, EQUIPOS Y PARTICIPANTES
-- ============================================================================

CREATE TABLE activity_type (
    id          BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    code        VARCHAR(40) NOT NULL UNIQUE,
    name        VARCHAR(100) NOT NULL,
    description VARCHAR(500),
    is_active   BOOLEAN NOT NULL DEFAULT TRUE
);

CREATE TABLE activity (
    id                BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    grade_subject_id  BIGINT NOT NULL REFERENCES grade_subject(id),
    academic_period_id BIGINT NOT NULL REFERENCES academic_period(id),
    activity_type_id  BIGINT NOT NULL REFERENCES activity_type(id),
    title             VARCHAR(200) NOT NULL,
    description       TEXT,
    participation_mode VARCHAR(15) NOT NULL,
    starts_at         TIMESTAMPTZ,
    due_at            TIMESTAMPTZ,
    status            VARCHAR(20) NOT NULL DEFAULT 'DRAFT',
    created_at        TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    created_by        BIGINT NOT NULL REFERENCES app_user(id),
    updated_at        TIMESTAMPTZ,
    updated_by        BIGINT REFERENCES app_user(id),
    CONSTRAINT ck_activity_mode CHECK (participation_mode IN ('INDIVIDUAL', 'GROUP', 'BOTH')),
    CONSTRAINT ck_activity_status CHECK (status IN ('DRAFT', 'OPEN', 'CLOSED', 'PUBLISHED', 'CANCELLED')),
    CONSTRAINT ck_activity_dates CHECK (due_at IS NULL OR starts_at IS NULL OR due_at >= starts_at),
    CONSTRAINT uq_activity_context UNIQUE (id, grade_subject_id, academic_period_id)
);

CREATE TABLE team (
    id                BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    grade_subject_id  BIGINT NOT NULL REFERENCES grade_subject(id),
    academic_period_id BIGINT NOT NULL REFERENCES academic_period(id),
    name              VARCHAR(120) NOT NULL,
    description       VARCHAR(500),
    is_active         BOOLEAN NOT NULL DEFAULT TRUE,
    created_at        TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    created_by        BIGINT REFERENCES app_user(id),
    CONSTRAINT uq_team_context UNIQUE (id, grade_subject_id, academic_period_id),
    CONSTRAINT uq_team_name_context UNIQUE (grade_subject_id, academic_period_id, name)
);

CREATE TABLE team_member (
    id             BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    team_id        BIGINT NOT NULL,
    enrollment_id  BIGINT NOT NULL,
    grade_subject_id BIGINT NOT NULL,
    academic_period_id BIGINT NOT NULL,
    joined_at      TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    left_at        TIMESTAMPTZ,
    CONSTRAINT fk_team_member_team FOREIGN KEY
        (team_id, grade_subject_id, academic_period_id)
        REFERENCES team(id, grade_subject_id, academic_period_id),
    CONSTRAINT fk_team_member_enrollment FOREIGN KEY
        (enrollment_id, grade_subject_id, academic_period_id)
        REFERENCES student_enrollment(id, grade_subject_id, academic_period_id),
    CONSTRAINT uq_team_member_start UNIQUE (team_id, enrollment_id, joined_at),
    CONSTRAINT ck_team_member_dates CHECK (left_at IS NULL OR left_at >= joined_at)
);

-- Un participante representa exactamente un equipo o un estudiante.
-- Para evaluación individual de un integrante de un equipo, student_enrollment_id
-- identifica al estudiante; team_id puede conservar el equipo de contexto.
-- Se exige al menos un identificador y se impide registrar ambos como participante.
CREATE TABLE activity_participant (
    id                  BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    activity_id         BIGINT NOT NULL,
    grade_subject_id    BIGINT NOT NULL,
    academic_period_id  BIGINT NOT NULL,
    team_id             BIGINT,
    student_enrollment_id BIGINT,
    context_team_id     BIGINT,
    registered_at      TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT fk_participant_activity FOREIGN KEY
        (activity_id, grade_subject_id, academic_period_id)
        REFERENCES activity(id, grade_subject_id, academic_period_id),
    CONSTRAINT fk_participant_team FOREIGN KEY
        (team_id, grade_subject_id, academic_period_id)
        REFERENCES team(id, grade_subject_id, academic_period_id),
    CONSTRAINT fk_participant_student FOREIGN KEY
        (student_enrollment_id, grade_subject_id, academic_period_id)
        REFERENCES student_enrollment(id, grade_subject_id, academic_period_id),
    CONSTRAINT fk_participant_context_team FOREIGN KEY
        (context_team_id, grade_subject_id, academic_period_id)
        REFERENCES team(id, grade_subject_id, academic_period_id),
    CONSTRAINT ck_participant_exactly_one CHECK (
        (team_id IS NOT NULL AND student_enrollment_id IS NULL AND context_team_id IS NULL)
        OR
        (team_id IS NULL AND student_enrollment_id IS NOT NULL)
    ),
    CONSTRAINT ck_participant_context_team CHECK (
        context_team_id IS NULL OR student_enrollment_id IS NOT NULL
    ),
    CONSTRAINT uq_participant_activity UNIQUE (id, activity_id),
    CONSTRAINT uq_activity_team_participant UNIQUE (activity_id, team_id),
    CONSTRAINT uq_activity_student_participant UNIQUE (activity_id, student_enrollment_id)
);

-- ============================================================================
-- 4. RUBRICAS VERSIONADAS
-- ============================================================================

CREATE TABLE rubric (
    id          BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name        VARCHAR(160) NOT NULL,
    description TEXT,
    owner_user_id BIGINT REFERENCES app_user(id),
    is_active   BOOLEAN NOT NULL DEFAULT TRUE,
    created_at  TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    created_by  BIGINT REFERENCES app_user(id)
);

CREATE TABLE rubric_version (
    id          BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    rubric_id   BIGINT NOT NULL REFERENCES rubric(id),
    version_no  INTEGER NOT NULL,
    status      VARCHAR(20) NOT NULL DEFAULT 'DRAFT',
    total_weight NUMERIC(7,3) NOT NULL DEFAULT 100.000,
    created_at  TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    published_at TIMESTAMPTZ,
    created_by  BIGINT REFERENCES app_user(id),
    CONSTRAINT uq_rubric_version UNIQUE (rubric_id, version_no),
    CONSTRAINT uq_rubric_version_id_rubric UNIQUE (id, rubric_id),
    CONSTRAINT ck_rubric_version_no CHECK (version_no > 0),
    CONSTRAINT ck_rubric_total_weight CHECK (total_weight > 0),
    CONSTRAINT ck_rubric_version_status CHECK (status IN ('DRAFT', 'PUBLISHED', 'RETIRED'))
);

CREATE TABLE rubric_criterion (
    id                BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    rubric_version_id BIGINT NOT NULL REFERENCES rubric_version(id),
    title             VARCHAR(180) NOT NULL,
    description       TEXT,
    weight            NUMERIC(7,3) NOT NULL,
    sort_order        SMALLINT NOT NULL DEFAULT 1,
    is_required       BOOLEAN NOT NULL DEFAULT TRUE,
    CONSTRAINT uq_criterion_version UNIQUE (id, rubric_version_id),
    CONSTRAINT uq_criterion_order UNIQUE (rubric_version_id, sort_order),
    CONSTRAINT ck_criterion_weight CHECK (weight > 0 AND weight <= 100),
    CONSTRAINT ck_criterion_order CHECK (sort_order > 0)
);

CREATE TABLE performance_level (
    id          BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    criterion_id BIGINT NOT NULL REFERENCES rubric_criterion(id),
    name        VARCHAR(100) NOT NULL,
    description TEXT,
    score       NUMERIC(8,3) NOT NULL,
    sort_order  SMALLINT NOT NULL,
    CONSTRAINT uq_performance_level_name UNIQUE (criterion_id, name),
    CONSTRAINT uq_performance_level_score UNIQUE (criterion_id, score),
    CONSTRAINT uq_performance_level_id_criterion UNIQUE (id, criterion_id),
    CONSTRAINT ck_performance_level_score CHECK (score >= 0),
    CONSTRAINT ck_performance_level_order CHECK (sort_order > 0)
);

-- Una actividad puede utilizar una o más rúbricas/versiones.
CREATE TABLE activity_rubric (
    id                BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    activity_id       BIGINT NOT NULL REFERENCES activity(id),
    rubric_version_id BIGINT NOT NULL REFERENCES rubric_version(id),
    is_primary        BOOLEAN NOT NULL DEFAULT FALSE,
    assigned_at       TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT uq_activity_rubric UNIQUE (activity_id, rubric_version_id),
    CONSTRAINT uq_activity_rubric_id_version UNIQUE (id, rubric_version_id)
);

CREATE UNIQUE INDEX uq_activity_primary_rubric
    ON activity_rubric(activity_id)
    WHERE is_primary = TRUE;

-- ============================================================================
-- 5. EVALUACIONES
-- ============================================================================

CREATE TABLE evaluation (
    id                  BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    activity_participant_id BIGINT NOT NULL,
    activity_id         BIGINT NOT NULL,
    activity_rubric_id  BIGINT NOT NULL,
    rubric_version_id   BIGINT NOT NULL,
    evaluator_user_id   BIGINT NOT NULL REFERENCES app_user(id),
    attempt_no          SMALLINT NOT NULL DEFAULT 1,
    status              VARCHAR(20) NOT NULL DEFAULT 'DRAFT',
    evaluated_at        TIMESTAMPTZ,
    submitted_at        TIMESTAMPTZ,
    published_at        TIMESTAMPTZ,
    general_observation TEXT,
    created_at          TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    created_by          BIGINT NOT NULL REFERENCES app_user(id),
    updated_at          TIMESTAMPTZ,
    updated_by          BIGINT REFERENCES app_user(id),
    CONSTRAINT fk_evaluation_participant FOREIGN KEY
        (activity_participant_id, activity_id)
        REFERENCES activity_participant(id, activity_id),
    CONSTRAINT fk_evaluation_activity_rubric_version FOREIGN KEY
        (activity_rubric_id, rubric_version_id)
        REFERENCES activity_rubric(id, rubric_version_id),
    CONSTRAINT uq_evaluation_attempt UNIQUE
        (activity_participant_id, activity_rubric_id, evaluator_user_id, attempt_no),
    CONSTRAINT uq_evaluation_id_activity UNIQUE (id, activity_id),
    CONSTRAINT uq_evaluation_id_version UNIQUE (id, rubric_version_id),
    CONSTRAINT ck_evaluation_attempt CHECK (attempt_no > 0),
    CONSTRAINT ck_evaluation_status CHECK
        (status IN ('DRAFT', 'IN_PROGRESS', 'SUBMITTED', 'PUBLISHED', 'VOIDED'))
);

CREATE TABLE evaluation_detail (
    id                  BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    evaluation_id       BIGINT NOT NULL,
    rubric_version_id   BIGINT NOT NULL,
    criterion_id        BIGINT NOT NULL,
    performance_level_id BIGINT,
    score_awarded       NUMERIC(8,3) NOT NULL,
    observation         TEXT,
    created_at          TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT uq_evaluation_criterion UNIQUE (evaluation_id, criterion_id),
    CONSTRAINT fk_detail_evaluation_version FOREIGN KEY (evaluation_id, rubric_version_id)
        REFERENCES evaluation(id, rubric_version_id),
    CONSTRAINT fk_detail_criterion_version FOREIGN KEY (criterion_id, rubric_version_id)
        REFERENCES rubric_criterion(id, rubric_version_id),
    CONSTRAINT fk_detail_performance_level_criterion FOREIGN KEY
        (performance_level_id, criterion_id)
        REFERENCES performance_level(id, criterion_id),
    CONSTRAINT ck_score_awarded CHECK (score_awarded >= 0)
);

-- ============================================================================
-- 6. PARAMETROS Y AUDITORIA
-- ============================================================================

CREATE TABLE system_parameter (
    id          BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    code        VARCHAR(100) NOT NULL UNIQUE,
    value       TEXT NOT NULL,
    description VARCHAR(500),
    updated_at  TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_by  BIGINT REFERENCES app_user(id)
);

CREATE TABLE audit_log (
    id              BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    table_name      VARCHAR(100) NOT NULL,
    record_id       VARCHAR(100) NOT NULL,
    action          VARCHAR(20) NOT NULL,
    old_values      JSONB,
    new_values      JSONB,
    changed_at      TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    changed_by      BIGINT REFERENCES app_user(id),
    CONSTRAINT ck_audit_action CHECK (action IN ('INSERT', 'UPDATE', 'DELETE'))
);

-- ============================================================================
-- 7. INDICES DE CONSULTA
-- ============================================================================

CREATE INDEX ix_grade_subject_subject ON grade_subject(subject_id);
CREATE INDEX ix_enrollment_student ON student_enrollment(student_id);
CREATE INDEX ix_enrollment_context ON student_enrollment(grade_subject_id, academic_period_id);
CREATE INDEX ix_teacher_assignment_user ON teacher_assignment(teacher_user_id);
CREATE INDEX ix_activity_context ON activity(grade_subject_id, academic_period_id, status);
CREATE INDEX ix_team_context ON team(grade_subject_id, academic_period_id);
CREATE INDEX ix_team_member_enrollment ON team_member(enrollment_id);
CREATE INDEX ix_participant_activity ON activity_participant(activity_id);
CREATE INDEX ix_participant_team ON activity_participant(team_id) WHERE team_id IS NOT NULL;
CREATE INDEX ix_participant_student ON activity_participant(student_enrollment_id)
    WHERE student_enrollment_id IS NOT NULL;
CREATE INDEX ix_rubric_version_rubric ON rubric_version(rubric_id);
CREATE INDEX ix_criterion_version ON rubric_criterion(rubric_version_id);
CREATE INDEX ix_performance_level_criterion ON performance_level(criterion_id);
CREATE INDEX ix_activity_rubric_activity ON activity_rubric(activity_id);
CREATE INDEX ix_evaluation_evaluator ON evaluation(evaluator_user_id);
CREATE INDEX ix_evaluation_status ON evaluation(status);
CREATE INDEX ix_evaluation_detail_evaluation ON evaluation_detail(evaluation_id);
CREATE INDEX ix_audit_record ON audit_log(table_name, record_id, changed_at DESC);

-- ============================================================================
-- Los tipos de actividad son datos de catálogo, no valores ENUM:
-- se pueden agregar nuevos tipos mediante INSERT sin alterar la tabla activity.
--
-- 8. VISTAS DE RESULTADOS
-- ============================================================================

-- Total por evaluación. La escala final es la suma ponderada:
-- (puntos obtenidos / máximo del nivel del criterio) * ponderación del criterio.
-- Esta vista usa el score máximo disponible por criterio como denominador.
CREATE VIEW vw_evaluation_totals AS
SELECT
    e.id AS evaluation_id,
    e.activity_id,
    e.activity_participant_id,
    e.evaluator_user_id,
    e.status,
    CASE
        WHEN SUM(rc.weight) FILTER (WHERE ed.id IS NOT NULL) IS NULL THEN NULL
        ELSE ROUND(
            SUM(
                (ed.score_awarded / NULLIF(level_max.max_score, 0)) * rc.weight
            ) FILTER (WHERE ed.id IS NOT NULL),
            3
        )
    END AS weighted_score,
    COUNT(ed.id) AS evaluated_criteria,
    COUNT(rc.id) AS total_criteria
FROM evaluation e
JOIN activity_participant ap ON ap.id = e.activity_participant_id
JOIN activity_rubric ar ON ar.id = e.activity_rubric_id
JOIN rubric_version rv ON rv.id = ar.rubric_version_id
JOIN rubric_criterion rc ON rc.rubric_version_id = rv.id
LEFT JOIN evaluation_detail ed
    ON ed.evaluation_id = e.id AND ed.criterion_id = rc.id
LEFT JOIN LATERAL (
    SELECT MAX(pl.score) AS max_score
    FROM performance_level pl
    WHERE pl.criterion_id = rc.id
) level_max ON TRUE
GROUP BY e.id, e.activity_id, e.activity_participant_id, e.evaluator_user_id, e.status;

-- Resultados publicados por actividad y participante.
CREATE VIEW vw_activity_results AS
SELECT
    a.id AS activity_id,
    a.title AS activity_title,
    ap.id AS activity_participant_id,
    ap.team_id,
    ap.student_enrollment_id,
    e.id AS evaluation_id,
    e.evaluator_user_id,
    vet.weighted_score,
    e.published_at
FROM activity a
JOIN activity_participant ap ON ap.activity_id = a.id
JOIN evaluation e ON e.activity_participant_id = ap.id
JOIN vw_evaluation_totals vet ON vet.evaluation_id = e.id
WHERE e.status = 'PUBLISHED';

-- Ranking de equipos por actividad. Si existen varios docentes/evaluaciones
-- publicadas para el mismo equipo, primero se promedian sus resultados.
CREATE VIEW vw_team_ranking AS
WITH team_scores AS (
    SELECT
        ar.activity_id,
        ar.team_id,
        AVG(ar.weighted_score) AS final_score
    FROM vw_activity_results ar
    WHERE ar.team_id IS NOT NULL
    GROUP BY ar.activity_id, ar.team_id
)
SELECT
    activity_id,
    team_id,
    ROUND(final_score, 3) AS final_score,
    DENSE_RANK() OVER (
        PARTITION BY activity_id ORDER BY final_score DESC
    ) AS ranking_position
FROM team_scores;

-- Ranking individual. Para estudiantes con evaluación individual se usa
-- su promedio individual. No incorpora automáticamente la nota grupal:
-- esa regla debe definirse explícitamente antes de calcular una nota combinada.
CREATE VIEW vw_student_ranking AS
WITH student_scores AS (
    SELECT
        ar.activity_id,
        ar.student_enrollment_id,
        AVG(ar.weighted_score) AS final_score
    FROM vw_activity_results ar
    WHERE ar.student_enrollment_id IS NOT NULL
    GROUP BY ar.activity_id, ar.student_enrollment_id
)
SELECT
    ss.activity_id,
    se.student_id,
    ss.student_enrollment_id,
    ROUND(ss.final_score, 3) AS final_score,
    DENSE_RANK() OVER (
        PARTITION BY ss.activity_id ORDER BY ss.final_score DESC
    ) AS ranking_position
FROM student_scores ss
JOIN student_enrollment se ON se.id = ss.student_enrollment_id;

-- Ranking de proyectos: en este modelo, "proyecto" es un tipo de actividad.
-- La vista considera todas las actividades tipo PROJECT.
CREATE VIEW vw_project_ranking AS
SELECT
    tr.activity_id,
    a.title AS project_title,
    tr.team_id,
    tr.final_score,
    tr.ranking_position
FROM vw_team_ranking tr
JOIN activity a ON a.id = tr.activity_id
JOIN activity_type at ON at.id = a.activity_type_id
WHERE at.code = 'PROJECT';

-- Resultados agregados por grado y materia.
CREATE VIEW vw_grade_subject_results AS
SELECT
    a.grade_subject_id,
    a.academic_period_id,
    a.id AS activity_id,
    a.title AS activity_title,
    COUNT(DISTINCT ar.evaluation_id) AS published_evaluations,
    ROUND(AVG(ar.weighted_score), 3) AS average_score
FROM activity a
LEFT JOIN vw_activity_results ar ON ar.activity_id = a.id
GROUP BY a.grade_subject_id, a.academic_period_id, a.id, a.title;

-- ============================================================================
-- 9. DATOS BASE OPCIONALES
-- ============================================================================

INSERT INTO app_role (code, name, description) VALUES
    ('ADMIN', 'Administrador', 'Administración general del sistema'),
    ('TEACHER', 'Docente', 'Evaluación de actividades asignadas'),
    ('STUDENT', 'Estudiante', 'Participación en actividades')
ON CONFLICT (code) DO NOTHING;

INSERT INTO activity_type (code, name, description) VALUES
    ('TASK', 'Tarea', 'Tarea individual o grupal'),
    ('PROJECT', 'Proyecto', 'Proyecto académico individual o grupal'),
    ('PRESENTATION', 'Exposición', 'Presentación oral o demostración'),
    ('EXAM', 'Examen', 'Evaluación o prueba académica'),
    ('OTHER', 'Otra actividad', 'Actividad evaluable configurable')
ON CONFLICT (code) DO NOTHING;

COMMIT;

-- ============================================================================
-- NOTAS DE IMPLEMENTACION / REGLAS QUE REQUIEREN VALIDACION
-- ============================================================================
-- A. La suma de rubric_criterion.weight por versión debe ser 100.
--    Validar al publicar la versión (servicio/API o trigger diferido).
--
-- B. performance_level.score debe estar dentro de la escala que defina el
--    negocio. La vista normaliza cada criterio respecto al mayor nivel.
--
-- C. activity_participant.context_team_id debe corresponder al equipo al que
--    pertenece el estudiante en team_member. Validar al insertar y al evaluar.
--
-- D. La vista vw_evaluation_totals calcula el promedio ponderado sobre los
--    criterios existentes en la versión. La publicación debe exigir que estén
--    completos los criterios obligatorios.
--
-- E. La nota individual combinada con la grupal no se calcula aún. Falta
--    establecer el porcentaje grupal/individual (por ejemplo 70/30).
--
-- F. Las vistas de ranking muestran resultados por actividad. Para ranking
--    acumulado por período/grado/materia habrá que acordar la fórmula.
--
-- G. La API debe comprobar que el evaluador tenga teacher_assignment vigente
--    para el grade_subject y academic_period de la actividad.
--
-- H. La base permite varias evaluaciones/intentos por participante, rúbrica y
--    docente. La API debe decidir cuándo se permite un nuevo intento.
