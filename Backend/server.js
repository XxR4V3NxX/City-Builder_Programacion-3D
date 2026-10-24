
require("dotenv").config();

const express = require("express");
const path = require("path");
const pool = require("./db");

const app = express();
app.use(express.json());
app.use(express.static(path.join(__dirname, "public")));

const PORT = Number(process.env.PORT || 3000);

// Comprobar que el backend responde.
app.get("/test", async (req, res) => {
    try {
        await pool.query("SELECT 1");
        res.json({
            success: true,
            message: "Node.js conectado con PostgreSQL"
        });
    } catch (error) {
        console.error(error);
        res.status(500).json({
            success: false,
            message: "Error de conexion con PostgreSQL"
        });
    }
});

// Guardar una partida nueva o actualizar una existente.
app.post("/city/save", async (req, res) => {
    const { id, name, money, population, buildings } = req.body;

    if (
        typeof name !== "string" ||
        !name.trim() ||
        !Number.isSafeInteger(money) ||
        money < 0 ||
        !Number.isSafeInteger(population) ||
        population < 0 ||
        !Array.isArray(buildings)
    ) {
        return res.status(400).json({
            success: false,
            message: "Datos de partida invalidos"
        });
    }

    for (const b of buildings) {
        if (
            typeof b.building_type !== "string" ||
            !b.building_type.trim() ||
            !Number.isSafeInteger(b.building_level ?? 1) ||
            (b.building_level ?? 1) < 1 ||
            !Number.isFinite(b.position_x) ||
            !Number.isFinite(b.position_z) ||
            !Number.isFinite(b.rotation_y ?? 0)
        ) {
            return res.status(400).json({
                success: false,
                message: "Hay datos de edificio invalidos"
            });
        }
    }

    const client = await pool.connect();

    try {
        await client.query("BEGIN");

        let cityId;

        if (id == null) {
            // Crear una partida nueva.
            const result = await client.query(
                `INSERT INTO cities (name, money, population)
                 VALUES ($1, $2, $3)
                 RETURNING id`,
                [name.trim(), money, population]
            );

            cityId = result.rows[0].id;
        } else {
            // Actualizar una partida existente.
            if (!Number.isSafeInteger(id) || id < 1) {
                await client.query("ROLLBACK");
                return res.status(400).json({
                    success: false,
                    message: "ID de partida invalido"
                });
            }

            const result = await client.query(
                `UPDATE cities
                 SET name = $1, money = $2, population = $3
                 WHERE id = $4
                 RETURNING id`,
                [name.trim(), money, population, id]
            );

            if (result.rowCount === 0) {
                await client.query("ROLLBACK");
                return res.status(404).json({
                    success: false,
                    message: "No existe esa partida"
                });
            }

            cityId = result.rows[0].id;

            // Sustituir los edificios guardados por los actuales.
            await client.query(
                "DELETE FROM buildings WHERE city_id = $1",
                [cityId]
            );
        }

        // Insertar los edificios de la partida.
        for (const b of buildings) {
            await client.query(
                `INSERT INTO buildings
                 (city_id, building_type, building_level,
                  position_x, position_z, rotation_y)
                 VALUES ($1, $2, $3, $4, $5, $6)`,
                [
                    cityId,
                    b.building_type,
                    b.building_level ?? 1,
                    b.position_x,
                    b.position_z,
                    b.rotation_y ?? 0
                ]
            );
        }

        await client.query("COMMIT");

        res.json({
            success: true,
            message: "Partida guardada correctamente",
            city_id: cityId
        });
    } catch (error) {
        await client.query("ROLLBACK");
        console.error(error);

        res.status(500).json({
            success: false,
            message: "No se pudo guardar la partida"
        });
    } finally {
        client.release();
    }
});

// Cargar una partida y todos sus edificios.
app.get("/city/load/:id", async (req, res) => {
    const cityId = Number(req.params.id);

    if (!Number.isSafeInteger(cityId) || cityId < 1) {
        return res.status(400).json({
            success: false,
            message: "ID de partida invalido"
        });
    }

    try {
        const cityResult = await pool.query(
            `SELECT id, name, money, population
             FROM cities
             WHERE id = $1`,
            [cityId]
        );

        if (cityResult.rowCount === 0) {
            return res.status(404).json({
                success: false,
                message: "Partida no encontrada"
            });
        }

        const buildingsResult = await pool.query(
            `SELECT building_type, building_level,
                    position_x, position_z, rotation_y
             FROM buildings
             WHERE city_id = $1
             ORDER BY id`,
            [cityId]
        );

        res.json({
            success: true,
            city: cityResult.rows[0],
            buildings: buildingsResult.rows
        });
    } catch (error) {
        console.error(error);

        res.status(500).json({
            success: false,
            message: "No se pudo cargar la partida"
        });
    }
});

// Ranking de partidas, ordenadas por población y dinero.
app.get("/leaderboard", async (req, res) => {
    const limit = Math.min(Number(req.query.limit || 10), 100);

    if (!Number.isSafeInteger(limit) || limit < 1) {
        return res.status(400).json({
            success: false,
            message: "Limite invalido"
        });
    }

    try {
        const result = await pool.query(
            `SELECT c.id, c.name, c.money, c.population,
                    COUNT(b.id)::int AS building_count
             FROM cities c
             LEFT JOIN buildings b ON b.city_id = c.id
             GROUP BY c.id
             ORDER BY c.population DESC, c.money DESC
             LIMIT $1`,
            [limit]
        );

        res.json({
            success: true,
            leaderboard: result.rows
        });
    } catch (error) {
        console.error(error);

        res.status(500).json({
            success: false,
            message: "No se pudo cargar el ranking"
        });
    }
});

app.listen(PORT, "127.0.0.1", () => {
    console.log(`Backend activo en http://127.0.0.1:${PORT}`);
});
