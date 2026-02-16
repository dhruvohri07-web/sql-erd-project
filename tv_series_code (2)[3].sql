-- Create view top_series_cast(series_id, series_title, cast). This view should have a data row 
-- for each series with rating at least 4.00. Attribute cast is a comma-separated list of the 
-- names of all actors who play in at least one episode of this series. Avoid listing the same 
-- name multiple times in the cast of a series.  

CREATE OR REPLACE VIEW top_series_cast AS
SELECT 
    s.series_id,
    s.series_title,
    GROUP_CONCAT(DISTINCT a.actor_name ORDER BY a.actor_name SEPARATOR ', ') AS cast
FROM series s
JOIN episodes e ON s.series_id = e.series_id
JOIN actor_episode ae ON e.episode_id = ae.episode_id
JOIN actors a ON ae.actor_id = a.actor_id
WHERE s.rating >= 4.00
GROUP BY s.series_id, s.series_title;


-- Create view actor_minutes(actor_id, actor_name, total_minutes_played). This view should 
-- have a data row for each actor_id. Attribute total_minutes_played is the total minutes 
-- played by all users of episodes featuring this actor (based on table user_history). 

DROP VIEW IF EXISTS actor_minutes;

CREATE VIEW actor_minutes AS
SELECT
    act.actor_id,
    act.actor_name,
    COALESCE(SUM(uh.minutes_played), 0) AS total_minutes_played
FROM actors AS act
LEFT JOIN actor_episode AS actorep
    ON actorep.actor_id = act.actor_id
LEFT JOIN user_history AS uh
    ON uh.episode_id = actorep.episode_id
GROUP BY
    act.actor_id, act.actor_name;

-- Write trigger AdjustRating that does the following. When a new data row is inserted into 
-- table user_history with minutes_played = x: 

DELIMITER $$

CREATE TRIGGER AdjustRating
BEFORE INSERT ON user_history
FOR EACH ROW
BEGIN
    DECLARE ep_length REAL;
    DECLARE ser_id INT;
    DECLARE current_rating DOUBLE;

    -- a. Get the episode length and its series
    SELECT episode_length, series_id
    INTO ep_length, ser_id
    FROM episodes
    WHERE episode_id = NEW.episode_id;

    -- Clamp minutes_played to episode_length
    IF NEW.minutes_played > ep_length THEN
        SET NEW.minutes_played = ep_length;
    END IF;

    -- b. Add 0.0001 * minutes_played to series rating (max 5.00)
    SELECT rating INTO current_rating
    FROM series
    WHERE series_id = ser_id;

    IF current_rating < 5.00 THEN
        UPDATE series
        SET rating = LEAST(5.00, current_rating + (0.0001 * NEW.minutes_played))
        WHERE series_id = ser_id;
    END IF;

END$$

DELIMITER ;

--  Write stored procedure AddEpisode(s_id, s_number, e_number, e_title, e_length). The 
-- procedure should check if the argument s_id is a series_id that already exists in 
-- table series and if this series does not already have an episode with number e_number for 
-- season s_number. If both conditions are satisfied, then the procedure should insert a new 
-- data row into table episodes with: 


DELIMITER //

CREATE PROCEDURE AddEpisode(
    IN s_id INT,
    IN s_number TINYINT,
    IN e_number TINYINT,
    IN e_title VARCHAR(128),
    IN e_length REAL
)
BEGIN
    DECLARE series_exists INT DEFAULT 0;
    DECLARE episode_exists INT DEFAULT 0;
    
    -- Check if series_id exists in table series
    SELECT COUNT(*) INTO series_exists 
    FROM series 
    WHERE series_id = s_id;
    
    -- Check if episode with same season_number and episode_number already exists for this series
    SELECT COUNT(*) INTO episode_exists 
    FROM episodes 
    WHERE series_id = s_id 
    AND season_number = s_number 
    AND episode_number = e_number;
    
    -- If both conditions are satisfied, insert the new episode
    IF series_exists > 0 AND episode_exists = 0 THEN
        INSERT INTO episodes (
            series_id, 
            season_number, 
            episode_number, 
            episode_title, 
            episode_length, 
            date_of_release
        ) VALUES (
            s_id,
            s_number,
            e_number,
            e_title,
            e_length,
            CURDATE()
        );
    END IF;
END //

DELIMITER ;


-- Write stored function GetEpisodeList(s_id, s_number) which returns a comma-separated 
-- list of the titles of all episodes of season s_number of series with season_id = s_id. The 
-- titles in the comma-separated list must be in ascending order by episode_number.

DELIMITER //

CREATE FUNCTION GetEpisodeList(
    s_id INT(10),
    s_number TINYINT(4)
)
RETURNS VARCHAR(1000)
DETERMINISTIC
READS SQL DATA
BEGIN
    DECLARE episode_list VARCHAR(1000);
    
    SELECT GROUP_CONCAT(episode_title ORDER BY episode_number SEPARATOR ', ')
    INTO episode_list
    FROM episodes
    WHERE series_id = s_id AND season_number = s_number;
    
    RETURN episode_list;
END//

DELIMITER ;
