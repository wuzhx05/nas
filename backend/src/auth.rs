use actix_web::dev::Extensions;
use actix_web::rt::net::TcpStream;
use x509_parser::prelude::*;
use std::any::Any;

/// 已通过身份验证的用户信息
#[derive(Debug, Clone)]
pub struct AuthUser(pub String);

/// TLS连接建立时的回调函数
/// 
/// 用于从TLS握手中提取客户端证书，并验证身份（CN）。
/// 如果验证成功，将AuthUser注入到连接数据中。
pub fn on_connect(connection: &dyn Any, data: &mut Extensions) {
    use std::any::TypeId;
    use actix_tls::accept::rustls_0_23::TlsStream;

    let conn_type_id = connection.type_id();
    let tls_stream_id = TypeId::of::<TlsStream<TcpStream>>();
    
    if conn_type_id == tls_stream_id {
         // It IS the correct type, so downcast MUST succeed
         if let Some(tls_stream) = connection.downcast_ref::<TlsStream<TcpStream>>() {
            let (_, session) = tls_stream.get_ref();
            if let Some(certs) = session.peer_certificates() {
                if let Some(cert) = certs.first() {
                    if let Ok((_, x509)) = X509Certificate::from_der(cert.as_ref()) {
                        if let Some(subject) = x509.subject().iter_common_name().next() {
                            if let Ok(cn_str) = subject.as_str() {
                                log::info!("Identity Verified: User=[{}]", cn_str);
                                data.insert(AuthUser(cn_str.to_string()));
                            }
                        }
                    }
                } else {
                    log::warn!("TLS Handshake succeeded but no client certs found.");
                }
            } else {
                log::warn!("TLS session has no peer certificates (Client Auth optional?)");
            }
         }
    } else {
        // TCP Stream handling code removed for brevity as it's mostly debug log
    }
}
