package com.rally.analysis.service;

import java.io.IOException;
import java.nio.file.FileVisitResult;
import java.nio.file.Files;
import java.nio.file.LinkOption;
import java.nio.file.Path;
import java.nio.file.Paths;
import java.nio.file.SimpleFileVisitor;
import java.nio.file.attribute.BasicFileAttributes;
import java.util.Base64;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.UUID;

import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.HttpStatus;
import org.springframework.http.client.SimpleClientHttpRequestFactory;
import org.springframework.stereotype.Service;
import org.springframework.web.client.RestClientException;
import org.springframework.web.client.RestTemplate;
import org.springframework.web.server.ResponseStatusException;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.fasterxml.jackson.databind.node.ObjectNode;
import com.rally.analysis.dao.AnalysisDao;
import com.rally.analysis.dto.AnalysisDto;

@Service
public class AnalysisService {
	private final AnalysisDao dao;
	// 원본 영상 저장 폴더
	private final Path uploadDir;

	// AI 분석 결과 저장 폴더
	private final Path resultDir;

	// 허용 영상 확장자
	private final Set<String> videoExtensions =
	        Set.of("mp4", "mov", "avi", "mkv", "webm", "3gp");
	
	//AI 서버 주소
	private final String aiServerUrl;
	
	//http통신 객체
	private final RestTemplate restTemplate;
	private final ObjectMapper mapper = new ObjectMapper();
	
	@Autowired
	public AnalysisService(AnalysisDao dao,
	        @Value("${RALLY_MEDIA_DIR:C:/rally}") String mediaDir,
	        @Value("${RALLY_AI_BASE_URL:http://127.0.0.1:8000}") String aiServerUrl) {
		this.dao = dao;
		Path mediaDirectory = Paths.get(mediaDir).toAbsolutePath().normalize();
		this.uploadDir = mediaDirectory.resolve("upload");
		this.resultDir = mediaDirectory.resolve("result");
		this.aiServerUrl = aiServerUrl.replaceFirst("/+$", "");
		
		SimpleClientHttpRequestFactory factory = 
				new SimpleClientHttpRequestFactory();
		
		factory.setConnectTimeout(3000);
		factory.setReadTimeout(5000);
		
		restTemplate = new RestTemplate(factory);
	}
	public Path uploadDirectory() {
		return uploadDir;
	}

	public Path resultDirectory(UUID id) {
		return resultDir.resolve(id.toString());
	}

	// 저장된 분석 통계와 히트맵 읽기 (결과가 없으면 null, 조회 권한은 호출하는 쪽에서 확인)
	public ObjectNode result(UUID id) throws IOException {
		Path dir = resultDirectory(id);
		Path file = dir.resolve("statistics.json");
		if (!Files.isRegularFile(file)) return null;
		ObjectNode body = mapper.createObjectNode();
		body.set("statistics", mapper.readTree(file.toFile()));
		Path image = dir.resolve("heatmap.png");
		if (Files.isRegularFile(image))
			body.put("heatmap", Base64.getEncoder().encodeToString(Files.readAllBytes(image)));
		return body;
	}

	// 로그인 회원의 영상 목록 조회
	public List<AnalysisDto> list(String memberId) {

	    return dao.findByMemberId(memberId);
	}
	
	//영상 정보 등록
	public int write(AnalysisDto dto) {

	    String memberId = dto.getMemberId();
	    String title = dto.getTitle();
	    String originalName = dto.getOriginalName();
	    String videoPath = dto.getVideoPath();

	    return dao.write(
	            memberId,
	            title,
	            originalName,
	            videoPath
	    );
	}
	//AI서버 연결상태 확인
	public JsonNode health() {
		try {
			return restTemplate.getForObject(aiServerUrl+"/health", JsonNode.class);
		}catch(RestClientException e) {
			throw new ResponseStatusException(
				HttpStatus.BAD_GATEWAY,"AI 서버 연결 실패",e);
			}
		}
	//AI영상 분석 요청
	public JsonNode startAnalysis(String videoId) {
		Map<String,String>request = Map.of("video_id",videoId);
		
		try {
			JsonNode result =restTemplate.postForObject(
					aiServerUrl+"/analyze",
					request,JsonNode.class);
			if(result ==null) {
				throw new ResponseStatusException(
						HttpStatus.BAD_GATEWAY,
						"AI서버 응답이 없습니다.");
			}
			return result;
		}catch(RestClientException e) {
			throw new ResponseStatusException(
					HttpStatus.BAD_GATEWAY,
					"AI 분석 요청 실패",e);
		}
		
	}
	// AI 분석 진행 상태 조회 및 DB 업데이트
	public JsonNode status(String videoId) {

	    try {

	        // Python 서버에서 분석 상태 조회
	        JsonNode result = restTemplate.getForObject(
	                aiServerUrl + "/status/{videoId}",
	                JsonNode.class,
	                videoId
	        );

	        // 응답 데이터 확인
	        if (result == null || !result.hasNonNull("status")) {

	            throw new ResponseStatusException(
	                    HttpStatus.BAD_GATEWAY,
	                    "AI 분석 상태 응답이 없습니다."
	            );
	        }

	        // 분석 상태 추출
	        String status = result.get("status").asText();

	        // 유효한 분석 상태 확인
	        if (!Set.of(
	                "PENDING",
	                "PROCESSING",
	                "COMPLETED",
	                "FAILED"
	        ).contains(status)) {

	            throw new ResponseStatusException(
	                    HttpStatus.BAD_GATEWAY,
	                    "잘못된 분석 상태입니다."
	            );
	        }

	        // DB 분석 상태 업데이트
	        dao.updateStatus(videoId, status);

	        // Flutter에 분석 결과 반환
	        return result;

	    } catch (RestClientException e) {

	        throw new ResponseStatusException(
	                HttpStatus.BAD_GATEWAY,
	                "AI 분석 상태 조회 실패",
	                e
	        );
	    }
	}
	// AI 분석 결과 폴더 삭제
	private void deleteResultFolder(UUID videoId)
	        throws IOException {

	    // 해당 영상의 결과 폴더
	    Path folder = resultDir.resolve(
	            videoId.toString()
	    ).normalize();

	    // 결과 폴더 경로 검증
	    if (!resultDir.equals(folder.getParent())) {
	        throw new IOException("잘못된 분석 결과 경로입니다.");
	    }

	    // 결과 폴더가 없으면 종료
	    if (Files.notExists(folder, LinkOption.NOFOLLOW_LINKS)) {
	        return;
	    }

	    // 링크 및 실제 경로 확인
	    if (!Files.isDirectory(folder, LinkOption.NOFOLLOW_LINKS)
	            || Files.isSymbolicLink(folder)
	            || !folder.toRealPath().equals(
	                    resultDir.toRealPath().resolve(videoId.toString()))) {

	        throw new IOException("허용되지 않은 결과 폴더입니다.");
	    }

	    // 폴더 내부 파일 순회
	    Files.walkFileTree(folder, new SimpleFileVisitor<Path>() {

	        @Override
	        public FileVisitResult preVisitDirectory(
	                Path dir,
	                BasicFileAttributes attrs) throws IOException {

	            // 외부 폴더 연결 방지
	            if (attrs.isOther() || Files.isSymbolicLink(dir)
	                    || !dir.toRealPath().startsWith(folder.toRealPath())) {

	                throw new IOException("허용되지 않은 하위 폴더입니다.");
	            }

	            return FileVisitResult.CONTINUE;
	        }

	        // 파일 삭제
	        @Override
	        public FileVisitResult visitFile(
	                Path file,
	                BasicFileAttributes attrs) throws IOException {

	            Files.delete(file);

	            return FileVisitResult.CONTINUE;
	        }

	        // 내부 파일 삭제 후 폴더 삭제
	        @Override
	        public FileVisitResult postVisitDirectory(
	                Path dir,
	                IOException exc) throws IOException {

	            if (exc != null) {
	                throw exc;
	            }

	            Files.delete(dir);

	            return FileVisitResult.CONTINUE;
	        }
	    });
	}
	// 원본 영상 경로 검증
	private Path getOriginalVideoPath(
	        UUID videoId,
	        AnalysisDto dto) throws IOException {

	    if (dto.getVideoPath() == null
	            || dto.getVideoPath().isBlank()) {

	        throw new IOException("영상 경로가 없습니다.");
	    }

	    Path videoPath = Paths.get(dto.getVideoPath())
	            .toAbsolutePath()
	            .normalize();

	    // 원본 영상 저장 폴더 확인
	    if (!uploadDir.equals(videoPath.getParent())) {
	        throw new IOException("잘못된 영상 저장 경로입니다.");
	    }

	    String fileName = videoPath.getFileName().toString();

	    // 영상 UUID와 확장자 확인
	    boolean validFile = videoExtensions.stream()
	            .anyMatch(ext ->
	                    fileName.equals(videoId.toString() + "." + ext));

	    if (!validFile) {
	        throw new IOException("삭제할 영상 정보가 일치하지 않습니다.");
	    }

	    // 일반 영상 파일인지 확인
	    if (!Files.notExists(videoPath, LinkOption.NOFOLLOW_LINKS)
	            && !Files.isRegularFile(
	                    videoPath,
	                    LinkOption.NOFOLLOW_LINKS)) {

	        throw new IOException("허용되지 않은 영상 파일입니다.");
	    }

	    return videoPath;
	}
	// 영상 및 분석 결과 완전 삭제
	public void delete(UUID videoId, String memberId) {

	    // 로그인 확인
	    if (memberId == null || memberId.isBlank()) {

	        throw new ResponseStatusException(
	                HttpStatus.UNAUTHORIZED,
	                "로그인이 필요합니다."
	        );
	    }

	    // 본인 영상 조회
	    AnalysisDto dto = dao.findMyVideo(
	            videoId.toString(),
	            memberId
	    );

	    // 영상 존재 및 소유권 확인
	    if (dto == null) {

	        throw new ResponseStatusException(
	                HttpStatus.NOT_FOUND,
	                "본인의 분석 기록을 찾을 수 없습니다."
	        );
	    }

	    // DB 상태가 오래된 경우에도 실행 중인 Python 작업의 잠금은 존중한다.
        if (dto.getStatus() == null || !Set.of("PENDING", "PROCESSING",
                "COMPLETED", "FAILED").contains(dto.getStatus())) {
            throw new ResponseStatusException(HttpStatus.CONFLICT, "알 수 없는 분석 상태입니다.");
        }

        Path lock = uploadDir.resolve(videoId.toString() + ".lock");
        try {
            try {
                Files.createFile(lock);
            } catch (java.nio.file.FileAlreadyExistsException busy) {
                throw new ResponseStatusException(HttpStatus.CONFLICT,
                        "분석 또는 삭제 작업이 잠겨 있습니다.", busy);
            }

            try {
                Path videoPath = getOriginalVideoPath(videoId, dto);
                deleteResultFolder(videoId);
                Files.deleteIfExists(videoPath);
                if (dao.delete(dto.getId(), memberId) != 1) {
                    throw new ResponseStatusException(HttpStatus.CONFLICT,
                            "영상 파일 정리 후 DB 기록 삭제에 실패했습니다.");
                }
            } finally {
                Files.deleteIfExists(lock);
            }
            } catch (IOException e) {

	        throw new ResponseStatusException(
	                HttpStatus.INTERNAL_SERVER_ERROR,
	                "영상 파일 삭제 중 오류가 발생했습니다.",
	                e
	        );
	    }
	}
}
