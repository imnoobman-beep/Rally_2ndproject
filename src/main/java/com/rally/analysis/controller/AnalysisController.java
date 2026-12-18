package com.rally.analysis.controller;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.Paths;
import java.util.List;
import java.util.Locale;
import java.util.Set;
import java.util.UUID;

import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.CrossOrigin;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;
import org.springframework.web.bind.annotation.SessionAttribute;
import org.springframework.web.multipart.MultipartFile;
import org.springframework.web.server.ResponseStatusException;

import com.fasterxml.jackson.databind.JsonNode;
import com.rally.analysis.dto.AnalysisDto;
import com.rally.analysis.service.AnalysisService;
@CrossOrigin(
	    origins = {
	        "http://localhost:5000"
	    },
	    allowCredentials = "true"
	)

@RestController
@RequestMapping("/api/analyses")
public class AnalysisController {
	private final String uploadPath = "C:/rally/upload/";
	private final Set<String> allowedExtensions = Set.of("mp4", "mov", "avi", "mkv", "webm", "3gp");
	private final AnalysisService service;
	
	public AnalysisController(AnalysisService service) {
		
	    this.service=service;
	    
	}
	//AI 서버 연결상태 확인
	@GetMapping("/health")
	public JsonNode health() {
		return service.health();
	}
	// 영상 분석 진행 상태 조회
	@GetMapping("/status/{videoId}")
	public JsonNode status(
	        @PathVariable("videoId") UUID videoId) {

	    return service.status(videoId.toString());
	}

	// 로그인 회원의 영상 목록 조회
	@GetMapping(produces = "application/json;charset=UTF-8")
	public List<AnalysisDto> list(
	        @SessionAttribute(
	            name = "loginId",
	            required = false
	        ) String memberId) {

	    // 로그인 여부 확인
	    if (memberId == null || memberId.isBlank()) {

	        throw new ResponseStatusException(
	                HttpStatus.UNAUTHORIZED,
	                "로그인이 필요합니다."
	        );
	    }

	    // 회원별 영상 목록 조회
	    return service.list(memberId);
	}

	// 영상 정보 등록 테스트
	@PostMapping(consumes = "multipart/form-data")
	public ResponseEntity<JsonNode> write(
	        @RequestParam("title") String title,
	        @RequestParam("file") MultipartFile file,
	        @SessionAttribute(
	            name = "loginId",
	            required = false
	        ) String memberId) throws IOException {

	    // 로그인 여부 확인
	    if (memberId == null || memberId.isBlank()) {
	        throw new ResponseStatusException(
	                HttpStatus.UNAUTHORIZED,
	                "로그인이 필요합니다."
	        );
	    }
		// 제목 확인
		if (title.isBlank() || title.length() > 120) {
			throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "제목을 확인해주세요.");
		}

		// 파일이 비어있는지 확인
		if (file.isEmpty()) {
			throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "파일이 없습니다.");

		}
		// 원본 파일명 가져오기
		String originalName = file.getOriginalFilename();
		System.out.println("영상 제목: "+title);
		System.out.println("원본파일명: "+originalName);

		// MP4 확장자 확인
		if (originalName == null || originalName.length() > 255 || !originalName.contains(".")) {
			throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "잘못된 파일명입니다.");
		}
		// 확장자 추출
		String extension = originalName.substring(originalName.lastIndexOf(".") + 1).toLowerCase(Locale.ROOT);

		// 허용된 확장자 확인
		if (!allowedExtensions.contains(extension)) {
			throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "지원하지 않는 영상 형식입니다.");
		}
		// 저장 폴더 생성
		Path directory = Paths.get(uploadPath);
		Files.createDirectories(directory);

		// 영상 고유번호 생성
		String videoId=UUID.randomUUID().toString();
		
		//중복 방지를 위한 파일명 생성
		String saveName=videoId+"."+extension;

		// 최종 저장 경로
		Path savePath = directory.resolve(saveName);

		// DTO에 영상 정보 저장
		AnalysisDto dto = new AnalysisDto();

		dto.setTitle(title);
		dto.setMemberId(memberId);  
		dto.setOriginalName(originalName);
		dto.setVideoPath(savePath.toString());

		// 영상 파일 저장 및 DB 등록
		boolean registered = false;

		try {
			//영상 파일 저장
			file.transferTo(savePath);
			
			//영상정보DB등록
			int result = service.write(dto);
			
			//db등록실패 확인
			if (result !=1) {
				throw new ResponseStatusException(
						HttpStatus.INTERNAL_SERVER_ERROR,
						"영상 정보 등록 실패");
			}
			//db등록 완료
			registered=true;
			//ai서버에 영상분석요청
			JsonNode analysisResult=service.startAnalysis(videoId);
			//분석 요청 결과 반환
			return ResponseEntity.accepted().body(analysisResult);
		}finally{
			//등록 실패 시 저장한 파일 정리
			if(!registered) {
				Files.deleteIfExists(savePath);
			}
		}
		}
		  // 영상 분석 기록 및 파일 삭제
	    @DeleteMapping("/{videoId}")
	    public ResponseEntity<Void> delete(
	            @PathVariable("videoId") UUID videoId,
	            @SessionAttribute(
	                    name = "loginId",
	                    required = false
	            ) String memberId) {

	        // 로그인 여부 확인
	        if (memberId == null || memberId.isBlank()) {

	            throw new ResponseStatusException(
	                    HttpStatus.UNAUTHORIZED,
	                    "로그인이 필요합니다."
	            );
	        }

	        // 영상 및 분석 결과 삭제
	        service.delete(videoId, memberId);

	        // 삭제 성공
	        return ResponseEntity.noContent().build();
	    }
	}