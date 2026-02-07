use serde::Deserialize;
use std::fs;

#[derive(Debug, Deserialize)]
pub struct ServerConfig {
    pub workers: Option<usize>,
}

impl ServerConfig {
    pub fn load() -> Self {
        let config_content = fs::read_to_string("config.json").unwrap_or_else(|_| "{}".to_string());
        let mut config: ServerConfig = serde_json::from_str(&config_content).unwrap_or(ServerConfig { workers: None });

        if config.workers.is_none() {
            config.workers = Some(num_cpus::get());
        }

        config
    }
}
