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
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;
import org.springframework.web.multipart.MultipartFile;
import org.springframework.web.server.ResponseStatusException;

import com.fasterxml.jackson.databind.JsonNode;
import com.rally.analysis.command.AnalysisHealthCommand;
import com.rally.analysis.command.AnalysisListCommand;
import com.rally.analysis.command.AnalysisWriteCommand;
import com.rally.analysis.dto.AnalysisDto;

@RestController
@RequestMapping("/api/analyses")
public class AnalysisController {
	private final String uploadPath = "C:/rally/upload/";
	private final Set<String> allowedExtensions = Set.of("mp4", "mov", "avi", "mkv", "webm", "3gp");
	private final AnalysisListCommand listCommand;
	private final AnalysisWriteCommand writeCommand;
	private final AnalysisHealthCommand healthCommand;
	
	public AnalysisController(
	        AnalysisListCommand listCommand,
	        AnalysisWriteCommand writeCommand,
	        AnalysisHealthCommand healthCommand) {

	    this.listCommand = listCommand;
	    this.writeCommand = writeCommand;
	    this.healthCommand = healthCommand;
	}
	//AI 서버 연결상태 확인
	@GetMapping("/health")
	public JsonNode health() {
		return healthCommand.execute(null);
	}

	// 목록 조회
	@GetMapping(produces = "application/json;charset=UTF-8")
	public List<AnalysisDto> list() {
		return listCommand.execute(null);
	}

	// 영상 정보 등록 테스트
	@PostMapping(consumes = "multipart/form-data")
	public int write(@RequestParam("title") String title, @RequestParam("file") MultipartFile file) throws IOException {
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

		// 중복 방지를 위한 파일명 생성
		String saveName = UUID.randomUUID().toString() + "." + extension;

		// 최종 저장 경로
		Path savePath = directory.resolve(saveName);

		// DTO에 영상 정보 저장
		AnalysisDto dto = new AnalysisDto();

		dto.setTitle(title);
		dto.setOriginalName(originalName);
		dto.setVideoPath(savePath.toString());

		// 영상 파일 저장 및 DB 등록
		boolean registered = false;

		try {
			file.transferTo(savePath);

			int result = writeCommand.execute(dto);

			registered = (result == 1);

			return result;

		} finally {
			// 등록 실패 시 저장한 파일 정리
			if (!registered) {
				Files.deleteIfExists(savePath);
			}
		}
	}

}